resource "google_project_iam_custom_role" "sql_scheduler" {
  project     = var.project_id
  role_id     = "jobdeckSqlScheduler"
  title       = "JobDeck Cloud SQL scheduler"
  permissions = ["cloudsql.instances.get", "cloudsql.instances.update"]
}

resource "google_project_iam_member" "sql_scheduler" {
  project = var.project_id
  role    = google_project_iam_custom_role.sql_scheduler.name
  member  = "serviceAccount:${google_service_account.runtime["sql_scheduler"].email}"

  condition {
    title      = "JobDeck PostgreSQL only"
    expression = "resource.name == 'projects/${var.project_id}/instances/jobdeck-postgres'"
  }
}
