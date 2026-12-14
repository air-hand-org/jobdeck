resource "google_project_iam_custom_role" "hermes_cloud_run_service_reader" {
  project     = var.project_id
  role_id     = "hermesCloudRunServiceReader"
  title       = "Hermes Cloud Run Service Reader"
  description = "Read Cloud Run service configurations for cost analysis."
  permissions = [
    "run.services.get",
  ]
}

resource "google_project_iam_member" "hermes_cloud_run_service_reader" {
  project = var.project_id
  role    = google_project_iam_custom_role.hermes_cloud_run_service_reader.name
  member  = google_service_account.hermes_agent.member
}
