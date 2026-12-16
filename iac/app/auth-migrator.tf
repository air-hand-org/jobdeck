resource "random_id" "auth_migration" {
  byte_length = 8

  keepers = {
    image = local.images.auth_migrator
  }
}

resource "google_cloud_run_v2_job" "auth_migrator" {
  name     = "auth-db-migrator"
  location = var.region

  deletion_protection = false

  depends_on = [google_secret_manager_secret_version.application]

  template {
    template {
      service_account = local.runtime_service_accounts.auth_migrator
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
        image      = local.images.auth_migrator
        depends_on = ["cloud-sql-proxy"]

        env {
          name = "POSTGRESDB_URI"
          value = join("", [
            "postgresql://",
            urlencode(google_sql_user.migrate_users["auth"].name),
            "@",
            "localhost:5432/",
            google_sql_database.auth.name,
          ])
        }

        env {
          name  = "AUTH_JOB_WORKER_CLIENT_ID"
          value = "job-worker"
        }

        env {
          name = "AUTH_JOB_WORKER_SECRET_HASH"
          value_source {
            secret_key_ref {
              secret  = local.application_secrets["job-worker-client-secret-hash"]
              version = "latest"
            }
          }
        }

        env {
          name = "AUTH_TEST_USER_SECRET_HASH"
          value_source {
            secret_key_ref {
              secret  = local.application_secrets["test-user-client-secret-hash"]
              version = "latest"
            }
          }
        }

        env {
          name  = "PGOPTIONS"
          value = "-c role=${one(google_sql_user.migrate_users["auth"].database_roles)}"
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

resource "terraform_data" "auth_migration" {
  triggers_replace = random_id.auth_migration.hex

  provisioner "local-exec" {
    command = <<-EOT
      gcloud run jobs execute ${google_cloud_run_v2_job.auth_migrator.name} \
        --project=${var.project_id} \
        --region=${var.region} \
        --wait
    EOT
  }
}