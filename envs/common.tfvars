# Valores comunes a todas las capas. El Makefile también lee de aquí el nombre del bucket de state:
#   <project>-tfstate-<aws_account_id>-<aws_region>
#
# Mientras aws_account_id diga TU_ACCOUNT_ID la validación hace fallar el plan a propósito.
project        = "foundation"
aws_region     = "mx-central-1"
aws_account_id = "TU_ACCOUNT_ID"
