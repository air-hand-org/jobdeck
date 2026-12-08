resource "google_project_service" "telemetry" {
  project            = var.project_id
  service            = "telemetry.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "observability" {
  project            = var.project_id
  service            = "observability.googleapis.com"
  disable_on_destroy = false
}

resource "google_observability_bucket" "trace" {
  project   = var.project_id
  location  = var.region
  bucket_id = "_Trace"

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.observability]
}

resource "google_project_iam_member" "trace_writer" {
  for_each = toset(["ui", "auth"])

  project = var.project_id
  role    = "roles/telemetry.writer"
  member  = google_service_account.runtime[each.key].member

  depends_on = [google_project_service.telemetry, google_observability_bucket.trace]
}
