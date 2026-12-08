resource "google_project_iam_custom_role" "hermes_cloud_trace_reader" {
  project     = var.project_id
  role_id     = "hermesCloudTraceReader"
  title       = "Hermes Cloud Trace Reader"
  description = "List and retrieve traces through the Cloud Trace API."
  permissions = [
    "cloudtrace.traces.get",
    "cloudtrace.traces.list",
  ]
}

resource "google_project_iam_member" "hermes_cloud_trace_reader" {
  project = var.project_id
  role    = google_project_iam_custom_role.hermes_cloud_trace_reader.name
  member  = google_service_account.hermes_agent.member
}
