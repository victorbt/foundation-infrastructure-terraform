# Valores comunes a todas las capas de GCP. El Makefile también lee de aquí el nombre del bucket de
# state:
#   <project>-tfstate-<gcp_project_id>
#
# `project` es el nombre corto de la plantilla (prefijo de nombres); `gcp_project_id` es el ID del
# proyecto de GCP donde se crea todo. Mientras diga TU_PROJECT_ID la validación hace fallar el plan
# a propósito.
project        = "foundation"
gcp_project_id = "TU_PROJECT_ID"
gcp_region     = "northamerica-south1"
