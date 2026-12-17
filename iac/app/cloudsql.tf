resource "google_compute_global_address" "private_services" {
  name          = "jobdeck-private-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.jobdeck.id
}

resource "google_service_networking_connection" "private_services" {
  network                 = google_compute_network.jobdeck.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services.name]
}

resource "google_sql_database_instance" "shared" {
  depends_on = [google_service_networking_connection.private_services]

  name             = "jobdeck-postgres"
  region           = var.region
  database_version = "POSTGRES_18"
  settings {
    tier    = "db-f1-micro"
    edition = "ENTERPRISE"

    # Restore availability on deploy, even outside scheduled hours.
    activation_policy = "ALWAYS"

    data_api_access = "ALLOW_DATA_API"

    # Wednesday 09:00–10:00 JST (00:00–01:00 UTC).
    maintenance_window {
      day  = 3
      hour = 0
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.jobdeck.id
    }

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }
  }
}

resource "google_sql_user" "provisioner" {
  name     = trimsuffix(data.terraform_remote_state.bootstrap.outputs.deployer_service_account, ".gserviceaccount.com")
  instance = google_sql_database_instance.shared.name
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"

  database_roles = ["cloudsqlsuperuser"]
}

resource "google_sql_database" "auth" {
  name     = "auth"
  instance = google_sql_database_instance.shared.name
}

resource "google_sql_database" "job" {
  name     = "job"
  instance = google_sql_database_instance.shared.name
}

resource "google_sql_database" "ui" {
  name     = "ui"
  instance = google_sql_database_instance.shared.name
}

resource "google_sql_provision_script" "custom_functions" {
  for_each = toset([
    google_sql_database.auth.name,
    google_sql_database.job.name,
    google_sql_database.ui.name,
  ])

  script      = file("${path.module}/sql/custom_role_functions.sql")
  description = "sql to create custom functions"
  instance    = google_sql_database_instance.shared.name
  database    = each.value

  depends_on = [
    google_sql_user.provisioner
  ]
}

resource "google_sql_provision_script" "custom_roles" {
  for_each = toset([
    google_sql_database.auth.name,
    google_sql_database.job.name,
    google_sql_database.ui.name,
  ])

  script = templatefile(
    "${path.module}/sql/custom_roles.sql.tftpl",
    {
      app = each.value
    }
  )
  description = "sql to create custom roles"
  instance    = google_sql_database_instance.shared.name
  database    = each.value

  depends_on = [
    google_sql_user.provisioner,
    google_sql_provision_script.custom_functions,
  ]
}

resource "google_sql_user" "runtime_users" {
  for_each = {
    auth    = google_sql_database.auth.name,
    job_api = google_sql_database.job.name,
    ui      = google_sql_database.ui.name,
  }

  name     = trimsuffix(local.runtime_service_accounts[each.key], ".gserviceaccount.com")
  instance = google_sql_database_instance.shared.name
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"

  database_roles = [
    "${each.value}_runtime"
  ]

  depends_on = [
    google_sql_provision_script.custom_roles,
  ]
}

resource "google_sql_user" "migrate_users" {
  for_each = {
    auth    = google_sql_database.auth.name,
    job_api = google_sql_database.job.name,
    ui      = google_sql_database.ui.name,
  }

  name     = trimsuffix(local.runtime_service_accounts["${each.key}_migrator"], ".gserviceaccount.com")
  instance = google_sql_database_instance.shared.name
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"

  database_roles = [
    "${each.value}_migrator"
  ]

  depends_on = [
    google_sql_provision_script.custom_roles,
  ]
}
