resource "random_id" "ui_migration" {
  byte_length = 8

  keepers = {
    image = local.images.ui_migrator
  }
}

resource "google_cloud_run_v2_job" "ui_migrator" {
  name     = "ui-db-migrator"
  location = var.region

  deletion_protection = false

  template {
    template {
      service_account = local.runtime_service_accounts.ui_migrator
      timeout         = "360s"

      vpc_access {
        egress = "PRIVATE_RANGES_ONLY"

        network_interfaces {
          network    = google_compute_network.jobdeck.id
          subnetwork = google_compute_subnetwork.cloud_run.id
        }
      }

      containers {
        name       = "migrator"
        image      = local.images.ui_migrator
        depends_on = ["cloud-sql-proxy"]

        env {
          name  = "MIGRATOR_EXECUTE"
          value = "true"
        }

        env {
          name  = "ConnectionStrings__Postgres"
          value = "Host=127.0.0.1;Port=5432;Database=${google_sql_database.ui.name};Username=${google_sql_user.migrate_users["ui"].name}"
        }

        env {
          name  = "PGOPTIONS"
          value = "-c role=${one(google_sql_user.migrate_users["ui"].database_roles)}"
        }
      }

      containers {
        name  = "cloud-sql-proxy"
        image = local.cloud_sql_proxy_image
        args = [
          "--auto-iam-authn",
          "--lazy-refresh",
          "--private-ip",
          "--port", "5432",
          "--health-check",
          "--http-address=0.0.0.0",
          "--http-port=9090",
          "${var.project_id}:${var.region}:${google_sql_database_instance.shared.name}",
        ]

        startup_probe {
          http_get {
            path = "/readiness"
            port = 9090
          }
          failure_threshold = 30
          period_seconds    = 1
          timeout_seconds   = 1
        }
      }
    }
  }
}

resource "terraform_data" "ui_migration" {
  triggers_replace = random_id.ui_migration.hex

  provisioner "local-exec" {
    command = <<-EOT
      gcloud run jobs execute ${google_cloud_run_v2_job.ui_migrator.name} \
        --project=${var.project_id} \
        --region=${var.region} \
        --wait
    EOT
  }
}