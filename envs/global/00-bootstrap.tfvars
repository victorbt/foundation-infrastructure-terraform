# Tu usuario personal de GitHub. Mientras diga TU_USUARIO la validación hace fallar el plan a
# propósito, para que nunca se creen roles con un trust que no apunta a tu repo.
github_repository = "TU_USUARIO/foundation-infrastructure-terraform"

# Si la cuenta ya tiene el proveedor OIDC de GitHub (solo puede haber uno por cuenta), pon false y
# se usará el existente.
create_github_oidc_provider = true

# Un rol de apply por GitHub Environment. "shared" cubre los scopes global y regional.
apply_environments = {
  shared      = { state_prefixes = ["global", "regional"] }
  development = { state_prefixes = ["development"] }
  staging     = { state_prefixes = ["staging"] }
  production  = { state_prefixes = ["production"] }
}
