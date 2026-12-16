resource "google_cloud_scheduler_job" "cloud_sql" {
  for_each = {
    start = { schedule = "0 9 * * 1-5", policy = "ALWAYS" }
    stop  = { schedule = "0 0,18 * * *", policy = "NEVER" }
  }

  name      = "jobdeck-postgres-${each.key}"
  region    = var.region
  schedule  = each.value.schedule
  time_zone = "Asia/Tokyo"

  retry_config {
    retry_count          = 3
    min_backoff_duration = "60s"
    max_backoff_duration = "300s"
  }

  http_target {
    http_method = "PATCH"
    uri         = "https://sqladmin.googleapis.com/sql/v1beta4/projects/${var.project_id}/instances/${google_sql_database_instance.shared.name}"
    headers     = { "Content-Type" = "application/json" }
    body = base64encode(jsonencode({
      settings = { activationPolicy = each.value.policy }
    }))

    oauth_token {
      service_account_email = "jobdeck-sql-scheduler@${var.project_id}.iam.gserviceaccount.com"
      scope                 = "https://www.googleapis.com/auth/sqlservice.admin"
    }
  }
}
