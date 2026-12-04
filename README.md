# foundation-infrastructure-terraform

Plantilla de infraestructura base con Terraform, organizada por capas, para levantar la misma base
en **AWS** o **GCP** (Azure está pendiente). La estructura sigue el modelo de CDK (Stage → Stack →
Construct, props por ambiente) traducido a buenas prácticas de Terraform: un state por capa y
ambiente, módulos reutilizables y el mismo código para todos los ambientes.

Eliges la nube con `CLOUD`; todo lo demás se usa igual:

```bash
make plan CLOUD=aws ENV=staging LAYER=20-network
```

## Nubes y capas

| Capa | Qué levanta | AWS | GCP | Azure |
|---|---|---|---|---|
| `00-bootstrap` | State remoto cifrado e identidades de CI sin llaves | lista | lista | pendiente |
| `20-network` | Red privada con salida a internet | lista | lista | pendiente |
| `30-platform` | Balanceador, cluster de contenedores y WAF | lista | pendiente | pendiente |
| `40-postgresql` | PostgreSQL con credenciales en el gestor de secretos | lista | pendiente | pendiente |
| `10-global`, `15-edge`, `41-mongodb`, `42-redis`, `43-data-lakehouse`, `50-netbird`, `51-netbird-routing-peer`, `60-observability` | | pendiente | pendiente | pendiente |

Es igual en todas las nubes: los comandos, los scopes, la estructura de carpetas, los nombres de
las variables cuando el concepto existe y el contrato que cada capa publica para las siguientes.
Los recursos no son los mismos: cada nube tiene sus propios módulos.

| | AWS | GCP |
|---|---|---|
| Dónde se crea todo | Una cuenta (`aws_account_id`) | Un proyecto (`gcp_project_id`) |
| State | S3 + KMS, lock nativo | Cloud Storage + KMS, lock nativo |
| Bucket de state | `<project>-tfstate-<account>-<region>` | `<project>-tfstate-<gcp_project_id>` |
| Identidad de CI | OIDC de GitHub → roles de IAM | Workload Identity Federation → service accounts |
| Contrato entre capas | Un parámetro de SSM por valor: `/<project>/<scope>/<capa>/<nombre>` | Un JSON por capa en Cloud Storage: `gs://<project>-contract-<gcp_project_id>/<scope>/<capa>.json` |
| Salida a internet de la red privada | NAT instance (por costo) | Cloud NAT (administrado) |
| Metadatos por default | tags (`extra_tags`) | labels (`extra_labels`) |

El contrato usa los mismos nombres relativos en las dos nubes (`vpc/id`, `vpc/cidr-block`,
`vpc/subnets/private/ids`…) siempre que el concepto exista. En GCP va en un objeto y no en
Parameter Manager porque ahí los nombres no aceptan `/`, las versiones son inmutables y no hay un
alias para "la última".

## Estructura

| Idea de CDK | Aquí |
|---|---|
| Stage (global, regional, development…) | scope: `envs/<nube>/<scope>/` |
| Stack | capa: `layers/<nube>/<NN-capa>/`, un state por scope |
| Construct | `modules/<nube>/<módulo>/` |
| props por ambiente | `envs/<nube>/<scope>/<capa>.tfvars` |
| `cdk bootstrap` | `layers/<nube>/00-bootstrap` |
| Exports / lookups entre stacks | Contrato entre capas, con los mismos nombres en todas las nubes |

```
modules/<nube>/     módulos reutilizables (sin backend ni provider)
layers/<nube>/      root modules; el código es el mismo para todos los ambientes
  _shared/          shared.tf.tmpl: versiones, backend, variables comunes y provider de esa nube
envs/<nube>/
  common.tfvars     project y la cuenta o proyecto de la nube (única fuente)
  <scope>/<capa>.tfvars
```

Scopes: `global` (cuenta o proyecto), `regional` (servicios compartidos, p. ej. VPN),
`development`, `staging`, `production`.

## Requisitos

- Terraform según `.terraform-version` (`brew install hashicorp/tap/terraform`)
- tflint (`go install github.com/terraform-linters/tflint@v0.65.0`; queda en `~/go/bin`)
- trivy (`brew install trivy`)
- Credenciales de la nube que vayas a usar: AWS CLI, o `gcloud auth application-default login`

## Uso

```bash
make help
make init  CLOUD=aws ENV=staging LAYER=20-network
make plan  CLOUD=aws ENV=staging LAYER=20-network
make apply CLOUD=aws ENV=staging LAYER=20-network   # aplica exactamente el plan guardado
make check                                           # fmt, shared-check, validate, tflint, tests y tfvars-check (lo mismo que el CI)
make check CLOUD=gcp                                 # lo mismo, solo para una nube
make tfvars-check                                    # plan contra mocks de cada capa con el tfvars de cada ambiente
make new-layer CLOUD=gcp LAYER=20-network            # crea la carpeta con shared.tf
```

- `CLOUD`, `ENV` y `LAYER` son obligatorios para `init`, `plan`, `apply` y `output`: no hay nube
  por default, así nunca planeas una nube creyendo que es otra.
- El bucket de state y la ruta `<ENV>/<LAYER>` dentro de él los calcula el Makefile, así que nunca
  apuntan al state de otro ambiente.
- `scope` y `layer` también salen de `ENV`/`LAYER`, no de los tfvars.
- Cada ambiente usa su propio `TF_DATA_DIR` (`layers/<nube>/<capa>/.terraform/<scope>`).
- `shared.tf` de cada capa se genera desde `layers/<nube>/_shared/shared.tf.tmpl` con
  `make sync-shared`; `make check` falla si alguno quedó distinto.
- `make check` no necesita credenciales: los tests usan providers simulados.

## AWS

### Primer arranque

1. Pon tu cuenta en `envs/aws/common.tfvars` (`aws_account_id`) y tu usuario de GitHub en
   `envs/aws/global/00-bootstrap.tfvars` (`github_repository`). Mientras tengan los placeholders
   `TU_ACCOUNT_ID` / `TU_USUARIO`, el plan falla a propósito.
2. Con credenciales de administrador de **tu** cuenta:

```bash
cp layers/aws/00-bootstrap/local_backend_override.tf.example layers/aws/00-bootstrap/local_backend_override.tf
make bootstrap-local-init CLOUD=aws
make plan  CLOUD=aws ENV=global LAYER=00-bootstrap
make apply CLOUD=aws ENV=global LAYER=00-bootstrap
rm layers/aws/00-bootstrap/local_backend_override.tf
make init  CLOUD=aws ENV=global LAYER=00-bootstrap MIGRATE=1
```

### 00-bootstrap

- **State.** Bucket S3 cifrado con KMS, versionado, sin acceso público y solo por TLS. El lock usa
  los lock files nativos de S3, sin tabla de DynamoDB.
- **`terraform-plan`.** `ReadOnlyAccess`; se asume desde PRs y `main` de tu repo. Lee cualquier
  state y solo puede escribir lock files.
- **`terraform-apply-<environment>`.** Uno por GitHub Environment (`shared`, `development`,
  `staging`, `production`); cada uno solo escribe el state de su prefijo. Empieza con
  `AdministratorAccess` y conviene reducirlo por ambiente.

Si la cuenta ya tiene el proveedor OIDC de GitHub, pon `create_github_oidc_provider = false`.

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
- **Nodos EC2** (`modules/aws/stateful-node`).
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

## GCP

Todo se crea en un solo proyecto de GCP (`gcp_project_id`), igual que en AWS todo vive en una
cuenta; los scopes se separan por nombre y por prefijo de state.

### Primer arranque

1. Ten un proyecto de GCP con facturación activa y credenciales de Owner en él:

```bash
gcloud auth application-default login
```

2. Activa las dos APIs que Terraform necesita para poder activar las demás:

```bash
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project TU_PROJECT_ID
```

3. Pon tu proyecto en `envs/gcp/common.tfvars` (`gcp_project_id`) y tu usuario de GitHub en
   `envs/gcp/global/00-bootstrap.tfvars` (`github_repository`). Mientras tengan los placeholders
   `TU_PROJECT_ID` / `TU_USUARIO`, el plan falla a propósito.
4. Aplica el bootstrap con state local y después súbelo al bucket:

```bash
cp layers/gcp/00-bootstrap/local_backend_override.tf.example layers/gcp/00-bootstrap/local_backend_override.tf
make bootstrap-local-init CLOUD=gcp
make plan  CLOUD=gcp ENV=global LAYER=00-bootstrap
make apply CLOUD=gcp ENV=global LAYER=00-bootstrap
rm layers/gcp/00-bootstrap/local_backend_override.tf
make init  CLOUD=gcp ENV=global LAYER=00-bootstrap MIGRATE=1
```

### 00-bootstrap

- **APIs.** Activa IAM, IAM Credentials, STS, KMS, Cloud Storage, Service Usage y Resource Manager.
  Destruir la capa no las desactiva.
- **State.** Bucket de Cloud Storage en `gcp_region`, versionado, con acceso uniforme, sin acceso
  público y cifrado con una llave de KMS que rota cada 90 días. Bucket y llave llevan
  `prevent_destroy`. El state de cada capa queda en `<ENV>/<LAYER>/default.tfstate`.
- **Contrato.** Un segundo bucket, `<project>-contract-<gcp_project_id>`, con las mismas
  protecciones. Ahí publica cada capa su `<scope>/<capa>.json`.
- **Federación con GitHub.** Un workload identity pool con un proveedor OIDC que rechaza los
  tokens de cualquier repo que no sea el tuyo. No se crea ninguna llave de service account.
- **`terraform-plan`.** Roles `Viewer` y `Security Reviewer`; solo se puede usar desde PRs y `main`
  de tu repo. Lee cualquier state y contrato, y solo puede crear y borrar los objetos de lock.
- **`terraform-apply-<environment>`.** Una service account por GitHub Environment; solo se puede
  usar desde un job ligado a ese environment. Lee y escribe el state solo de sus prefijos, lee
  todos los contratos y escribe solo los de sus prefijos. Un rol propio (`terraformStateLister`)
  le deja listar el bucket de state sin poder leerlo. Empieza con `roles/owner` y conviene
  reducirlo por ambiente.

A diferencia de AWS, GCP permite varios proveedores OIDC de GitHub por proyecto, así que no hay
opción para reutilizar uno existente. Tres cosas no se pueden deshacer rápido: un key ring de KMS
nunca se borra, el ID de un pool borrado queda reservado 30 días y el de un rol propio, 37.

### 20-network

Va después de `00-bootstrap`, porque publica su contrato en el bucket que crea esa capa.

| Scope | Bloque | Zonas | Cloud NAT | Extras |
|---|---|---|---|---|
| regional | 10.10.0.0/16 | 2 | 1 IP estática | |
| development | 10.13.0.0/16 | 2 | IPs automáticas | |
| staging | 10.12.0.0/16 | 3 | IPs automáticas | |
| production | 10.11.0.0/16 | 3 | 2 IPs estáticas | flow logs |

- **VPC en modo custom**, con una subred regional /20 por nivel. En GCP una subred cubre todas las
  zonas de la región, así que hay una por nivel y no una por zona:
  - `public`: recursos con IP externa propia; no pasa por NAT.
  - `private`: sin IP externa; sale a internet por Cloud NAT.
  - `isolated`: sin IP externa y sin NAT, así que no tiene salida a internet.
- **Cloud NAT** administrado, solo para la subred privada. No hay instancia que dimensionar ni
  parchar. Con `nat_static_ip_count` reserva IPs fijas de salida, para allowlists de terceros.
- **Private Google Access** en las tres subredes: se llega a las APIs de Google (Cloud Storage,
  Artifact Registry) sin IP externa y sin pasar por NAT. Es el equivalente a los gateway endpoints.
- **Private services access.** Reserva el siguiente /20 y conecta la red con la de servicios de
  Google. Ahí viven Cloud SQL y Memorystore con IP privada; cumple el papel que en AWS tienen las
  subredes aisladas para RDS.
- **Firewall.** Una VPC custom no trae reglas, así que toda entrada está negada hasta que una
  capa agregue la suya.
- **Zonas.** `azs` no cambia la red; se publica en el contrato para que las siguientes capas
  coloquen ahí sus recursos zonales.
- **Bloques.** Los 10.10–10.13 no se traslapan con los de AWS (10.0–10.3), para poder conectar
  las dos nubes más adelante.
- **Flow logs.** Van a Cloud Logging; su retención se configura en el bucket de logs, no aquí.
- **Contrato.** Publica `<scope>/network.json` con `vpc/id`, `vpc/name`, `vpc/self-link`,
  `vpc/cidr-block`, `vpc/region`, `vpc/availability-zones`, `vpc/private-services/{range-name,cidr-block}`
  y, por nivel, `vpc/subnets/<nivel>/{ids,ipv4-cidr-blocks}`.

## GitHub

1. **Variables de repo**, según las nubes que uses:
   - AWS: `AWS_PLAN_ROLE_ARN` (output `plan_role_arn`) y, opcional, `AWS_REGION`.
   - GCP: `GCP_WORKLOAD_IDENTITY_PROVIDER` (output `workload_identity_provider`) y
     `GCP_PLAN_SERVICE_ACCOUNT` (output `plan_service_account_email`).
2. **Environments** `shared`, `development`, `staging` y `production`, los mismos para todas las
   nubes. Cada uno lleva la identidad de apply de cada nube como variable:
   - AWS: `AWS_APPLY_ROLE_ARN` (su ARN de `apply_role_arns`).
   - GCP: `GCP_APPLY_SERVICE_ACCOUNT` (su correo de `apply_service_account_emails`).

   Ponle reviewers obligatorios a `production` y `shared` (en repos privados personales depende
   de tu plan de GitHub).
3. `terraform-ci` corre en cada PR: fmt, validate, tflint, tests y trivy de todas las nubes, más
   el plan de las capas que cambiaron (en el resumen del job). Solo planea las nubes que ya
   tienen sus variables; las demás aparecen como omitidas en el resumen.
4. `terraform-apply` es manual, solo desde `main`, una nube y una capa a la vez, y nunca
   `00-bootstrap`.

## Reglas

- Los recursos con datos llevan `prevent_destroy`; las máquinas con estado ignoran cambios de imagen.
- Las contraseñas no se leen con `data` (quedarían en el state): se usan `ephemeral` y argumentos write-only.
- El contrato entre capas es su interfaz: cambiar un nombre es un cambio incompatible.
- Un módulo nunca mezcla nubes: lo común es el contrato y los nombres de las variables, no el código.

## Licencia

MIT. Ver [LICENSE](LICENSE).
