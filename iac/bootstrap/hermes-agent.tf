resource "google_service_account" "hermes_agent" {
  project      = var.project_id
  account_id   = "hermes-agent"
  display_name = "Hermes Agent"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_project_iam_member" "hermes_log_reader" {
  project = var.project_id
  role    = "roles/logging.viewer"
  member  = google_service_account.hermes_agent.member
}

resource "google_project_iam_member" "hermes_monitoring_reader" {
  project = var.project_id
  role    = "roles/monitoring.viewer"
  member  = google_service_account.hermes_agent.member
}

resource "google_storage_bucket_iam_member" "hermes_trace_reader" {
  bucket = google_storage_bucket.production_e2e_traces.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.hermes_agent.member
}
