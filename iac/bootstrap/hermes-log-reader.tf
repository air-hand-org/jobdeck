resource "google_service_account" "hermes_log_reader" {
  project      = var.project_id
  account_id   = "hermes-log-reader"
  display_name = "Hermes log reader"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_project_iam_member" "hermes_log_reader" {
  project = var.project_id
  role    = "roles/logging.viewer"
  member  = google_service_account.hermes_log_reader.member
}
