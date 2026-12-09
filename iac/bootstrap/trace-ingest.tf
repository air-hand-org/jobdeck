resource "google_observability_bucket" "trace" {
  project   = var.project_id
  location  = var.region
  bucket_id = "_Trace"

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.required["observability.googleapis.com"]]
}

resource "google_project_iam_member" "trace_writer" {
  for_each = toset(["ui", "auth", "job_api", "job_worker"])

  project = var.project_id
  role    = "roles/telemetry.writer"
  member  = google_service_account.runtime[each.key].member

  depends_on = [google_project_service.required["telemetry.googleapis.com"], google_observability_bucket.trace]
}
