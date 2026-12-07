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

resource "google_storage_bucket_iam_member" "hermes_trace_reader" {
  bucket = google_storage_bucket.production_e2e_traces.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.hermes_log_reader.member
}
