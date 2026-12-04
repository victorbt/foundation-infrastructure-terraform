# Tu usuario personal de GitHub. Mientras diga TU_USUARIO la validación hace fallar el plan a
# propósito, para que nunca se creen service accounts que confían en un repo que no es el tuyo.
github_repository = "TU_USUARIO/foundation-infrastructure-terraform"

# Una service account de apply por GitHub Environment. "shared" cubre los scopes global y regional.
apply_environments = {
  shared      = { state_prefixes = ["global", "regional"] }
  development = { state_prefixes = ["development"] }
  staging     = { state_prefixes = ["staging"] }
  production  = { state_prefixes = ["production"] }
}
