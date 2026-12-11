locals {
  trial_services = "jobdeck-auth|jobdeck-ui"
  trial_metric_labels = join(",", [
    "monitored_resource=\"cloud_run_revision\"",
    "project_id=\"${var.project_id}\"",
    "location=\"${var.region}\"",
    "service_name=~\"${local.trial_services}\"",
  ])
  trial_errors = "sum by (service_name) (increase({__name__=\"run.googleapis.com/request_count\",${local.trial_metric_labels},response_code_class=\"5xx\"}[10m]))"
}

resource "google_monitoring_alert_policy" "observability_trial_http_errors" {
  project      = var.project_id
  display_name = "JobDeck trial: repeated Cloud Run HTTP 5xx"
  combiner     = "OR"
  enabled      = true

  documentation {
    mime_type = "text/markdown"
    content   = "A Cloud Run service in the UI/auth trial reported repeated HTTP 5xx responses. Check the trial dashboard and the affected service's request logs by revision. This policy does not detect gRPC application errors returned over HTTP 200."
  }

  conditions {
    display_name = "At least 5 HTTP 5xx responses per service in 10 minutes"

    condition_prometheus_query_language {
      query               = "${local.trial_errors} >= 5"
      duration            = "0s"
      evaluation_interval = "60s"
    }
  }

  # Console incidents only until an operator chooses a notification channel.
  notification_channels = []

  depends_on = [google_project_service.required["monitoring.googleapis.com"]]
}
