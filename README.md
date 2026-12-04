# foundation-infrastructure-terraform

Plantilla de infraestructura base en AWS con Terraform, organizada por capas. La estructura sigue
el modelo de CDK (Stage → Stack → Construct, props por ambiente) traducido a buenas prácticas de
Terraform: un state por capa y ambiente, módulos reutilizables y el mismo código para todos los
ambientes.

## Estructura

| Idea de CDK | Aquí |
|---|---|
| Stage (global, regional, development…) | scope: `envs/<scope>/` |
| Stack | capa: `layers/<NN-capa>/`, un state por scope |
| Construct | `modules/<módulo>/` |
| props por ambiente | `envs/<scope>/<capa>.tfvars` |
| `cdk bootstrap` | `layers/00-bootstrap` |
| Exports / lookups entre stacks | Contrato en SSM: `/<project>/<scope>/<capa>/...` |

```
modules/          módulos reutilizables (sin backend ni provider)
layers/           root modules; el código es el mismo para todos los ambientes
  _shared/        shared.tf.tmpl: versiones, backend, variables comunes y provider
envs/
  common.tfvars   project, aws_region, aws_account_id (única fuente)
  backend.s3.tfbackend
  <scope>/<capa>.tfvars
```

Scopes: `global` (cuenta), `regional` (servicios compartidos, p. ej. VPN), `development`, `staging`,
`production`.

## Capas

| Capa | Estado | Qué crea |
|---|---|---|
| `00-bootstrap` | lista | Bucket de state (KMS, versionado, lock nativo de S3), OIDC de GitHub y roles de CI |
| `20-network` | lista | VPC, subredes pública/privada/aislada, NAT instance, endpoints S3/DynamoDB, flow logs |
| `30-platform` | lista | Certificado ACM (opcional), ALB, NLB (opcional), cluster ECS en EC2 + Fargate, Cloud Map, WAF (opcional) |
| `40-postgresql` | lista | PostgreSQL `standalone` (EC2), `patroni` (EC2 por AZ + NLB) o `rds`, credenciales en Secrets Manager, snapshots diarios |
| `10-global`, `15-edge`, `41-mongodb`, `42-redis`, `43-data-lakehouse`, `50-netbird`, `51-netbird-routing-peer`, `60-observability` | pendientes | |

### 20-network

| Scope | CIDR | AZs | NAT |
|---|---|---|---|
| regional | 10.0.0.0/16 | 2 | 1 × t4g.nano + EIP |
| development | 10.3.0.0/16 | 2 | 1 × t4g.nano |
| staging | 10.2.0.0/16 | 3 | 1 × t4g.nano |
| production | 10.1.0.0/16 | 3 | 3 × t4g.micro + EIP, flow logs 90 días |

- Subredes /24 asignadas por nivel y luego por AZ (pública, privada, aislada).
- Las subredes públicas no asignan IP pública automática; solo la NAT pide una.
- NAT instance en vez de NAT Gateway, por costo. Usa IMDSv2, acceso por Session Manager (sin SSH),
  root cifrado y `ignore_changes = [ami]`. Para rotar la AMI:
  `terraform apply -replace='module.network.aws_instance.nat["<az>"]'`.
- El security group default de la VPC queda sin reglas.
- Publica 13 parámetros en `/<project>/<scope>/network/vpc/...`: id, arn, cidr-block,
  availability-zones y, por nivel, `subnets/<nivel>/{ids,ipv4-cidr-blocks,route-table-ids}`.

### 30-platform

Lee la red de `/<project>/<scope>/network/...`, así que `20-network` del mismo scope va primero.

| Scope | Hosts ECS | Target | NLB | Extras |
|---|---|---|---|---|
| regional | 1 × t3.micro (1 AZ) | 75 % | público, UDP 3478 (STUN de la VPN) | |
| development | 1 × t3.xlarge (1 AZ) | 75 % | no | |
| staging | 2 × t3.large | 75 % | interno, 5432/5433 desde subredes privadas | |
| production | 3–6 × t3.large | 100 % | interno, 5432/5433 | protección contra scale-in, métricas de 1 min, ALB protegido contra borrado, WAF |

- **Dominio opcional.** Con `domain_name` + `hosted_zone_name` se emite `*.<dominio>` + `<dominio>`
  (validación DNS), el ALB sirve HTTPS (TLS 1.3/1.2) y el 80 redirige a 443. Sin dominio, el ALB
  solo escucha HTTP con un 404 por default: útil para dev o un sandbox, no para producción.
- **ALB compartido.** Responde 404 por default; cada aplicación agrega sus reglas de host/path al
  listener que publica el contrato. Descarta headers inválidos, preserva el Host y solo puede
  hablar con destinos dentro de la VPC.
- **ECS.**
  - Capacity provider sobre EC2 con managed scaling, managed draining y, opcionalmente,
    protección contra scale-in. También quedan disponibles FARGATE y FARGATE_SPOT.
  - Los hosts usan IMDSv2 con hop limit 1 y `ECS_AWSVPC_BLOCK_IMDS`, así que las tareas usan su
    task role y nunca el rol del host.
  - Disco raíz cifrado, acceso por Session Manager y rolling refresh cuando cambia el launch template.
- **Cloud Map.** El namespace `<scope>.<project>.internal` está configurado como default de
  Service Connect.
- **WAF.** Reglas administradas de AWS (Common, KnownBadInputs, SQLi, Linux) más rate limit por IP.
  Los logs van a CloudWatch con `authorization` y `cookie` redactados. `waf_count_only = true`
  sirve para afinar falsos positivos antes de bloquear.
- **Contrato.** Publica en `/<project>/<scope>/platform/...` los load balancers y sus listeners,
  el cluster, el capacity provider, el ASG, los SG, el namespace y, si existen, el certificado y el WAF.

### 40-postgresql

Lee `/<project>/<scope>/network/...` y `/<project>/<scope>/platform/...`, así que van primero
`20-network` y `30-platform` del mismo scope.

| Scope | Modo | Tamaño |
|---|---|---|
| regional | standalone | 1 × t4g.nano, 3 GiB |
| development | standalone | 1 × t4g.nano, 10 GiB |
| staging | patroni | 3 × t4g.small (uno por AZ), 80 GiB c/u, NLB 5432 escritura / 5433 lectura |
| production | rds | db.t4g.medium, PostgreSQL 17, 100–300 GiB gp3, single-AZ (`rds_multi_az = true` para HA) |

- **Contrato sin contraseñas.** Publica en `/<project>/<scope>/postgresql/` `mode`, `host`, `port`,
  `read-host`, `read-port`, `credentials-secret-arn` y `security-group-id`, más `nodes/dns-names` y
  `nodes/instance-ids` en los modos EC2. Los clientes leen usuario y contraseña del secreto.
- **Contraseñas.** En `rds` las administra RDS en Secrets Manager (`manage_master_user_password`).
  En los modos EC2, Terraform genera una contraseña efímera y la escribe con `secret_string_wo`,
  así que no queda ni en el state ni en el plan. Para rotarla, sube `credentials_version` y
  aplícala después en el motor.
- **Nodos EC2** (`modules/stateful-node`).
  - Volumen de datos gp3 cifrado aparte de la instancia, con `prevent_destroy`; solo se formatea
    si está vacío, así que reemplazar la instancia conserva los datos.
  - Se registran en Cloud Map: `postgresql.<namespace>`, o `postgresql-a/b/c` en patroni.
  - IMDSv2, acceso por Session Manager, y una AMI o un user data nuevos no reemplazan el nodo.
  - Snapshots diarios de los volúmenes con Data Lifecycle Manager.
- **Patroni.** Los target groups del NLB revisan la API REST de Patroni en el puerto 8008:
  `/primary` para 5432 y `/replica` para 5433. Cierran conexiones al desregistrar, así que tras un
  failover los clientes se reconectan al nuevo primario.
- **RDS.**
  - Vive en las subredes aisladas, sin ruta a internet.
  - Parameter group con `rds.force_ssl=1` y log de queries lentas.
  - Exporta logs a CloudWatch, autenticación IAM, deletion protection, snapshot final y `prevent_destroy`.
- **El motor no lo instala Terraform.** En los modos EC2 la capa deja listos nodos, disco,
  DNS y credenciales; PostgreSQL o Patroni + etcd se instalan con gestión de configuración
  (p. ej. Ansible por SSM usando `nodes/instance-ids`).

## Requisitos

- Terraform según `.terraform-version` (`brew install hashicorp/tap/terraform`)
- tflint (`go install github.com/terraform-linters/tflint@v0.65.0`; queda en `~/go/bin`)
- trivy (`brew install trivy`)

## Uso

```bash
make help
make init  ENV=staging LAYER=20-network
make plan  ENV=staging LAYER=20-network
make apply ENV=staging LAYER=20-network   # aplica exactamente el plan guardado
make check                                 # fmt, shared-check, validate, tflint, tests y tfvars-check (lo mismo que el CI)
make tfvars-check                          # plan contra mocks de cada capa con el tfvars de cada ambiente
make new-layer LAYER=30-platform           # crea la carpeta con shared.tf
```

- El bucket de state (`<project>-tfstate-<account>-<region>`) y la key (`<ENV>/<LAYER>/terraform.tfstate`)
  los calcula el Makefile, así que nunca apuntan al state de otro ambiente.
- `scope` y `layer` también salen de `ENV`/`LAYER`, no de los tfvars.
- Cada ambiente usa su propio `TF_DATA_DIR` (`layers/<capa>/.terraform/<scope>`).
- `shared.tf` de cada capa se genera desde `layers/_shared/shared.tf.tmpl` con `make sync-shared`;
  `make check` falla si alguno quedó distinto.

## Primer arranque

1. Pon tu cuenta en `envs/common.tfvars` (`aws_account_id`) y tu usuario de GitHub en
   `envs/global/00-bootstrap.tfvars` (`github_repository`). Mientras tengan los placeholders
   `TU_ACCOUNT_ID` / `TU_USUARIO`, el plan falla a propósito.
2. Con credenciales de administrador de **tu** cuenta:

```bash
cp layers/00-bootstrap/local_backend_override.tf.example layers/00-bootstrap/local_backend_override.tf
make bootstrap-local-init
make plan  ENV=global LAYER=00-bootstrap
make apply ENV=global LAYER=00-bootstrap
rm layers/00-bootstrap/local_backend_override.tf
make init  ENV=global LAYER=00-bootstrap MIGRATE=1
```

Roles que crea:

- `terraform-plan`: `ReadOnlyAccess`, se asume desde PRs y `main` de tu repo.
- `terraform-apply-<environment>`: uno por GitHub Environment (`shared`, `development`, `staging`,
  `production`); cada uno solo escribe el state de su prefijo. Empieza con `AdministratorAccess`
  y conviene reducirlo por ambiente.

Si la cuenta ya tiene el proveedor OIDC de GitHub, pon `create_github_oidc_provider = false`.

## GitHub

1. Variables de repo: `AWS_PLAN_ROLE_ARN` (output `plan_role_arn`) y, opcional, `AWS_REGION`.
2. Environments `shared`, `development`, `staging`, `production`, cada uno con la variable
   `AWS_APPLY_ROLE_ARN` (su ARN de `apply_role_arns`). Ponle reviewers obligatorios a
   `production` y `shared` (en repos privados personales depende de tu plan de GitHub).
3. `terraform-ci` corre en cada PR: fmt, validate, tflint, tests, trivy y el plan de las capas
   que cambiaron (en el resumen del job).
4. `terraform-apply` es manual, solo desde `main`, una capa a la vez y nunca `00-bootstrap`.

## Reglas

- Los recursos con datos llevan `prevent_destroy`; las EC2 con estado ignoran cambios de AMI.
- Las contraseñas no se leen con `data` (quedarían en el state): se usan `ephemeral` y argumentos write-only.
- El contrato SSM es la interfaz entre capas: cambiar un nombre es un cambio incompatible.

## Licencia

MIT. Ver [LICENSE](LICENSE).
