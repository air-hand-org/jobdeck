resource "google_apphub_boundary" "jobdeck" {
  project  = var.project_id
  location = "global"
  crm_node = "projects/${data.google_project.current.number}"

  depends_on = [google_project_service.required["apphub.googleapis.com"]]
}

resource "google_apphub_application" "jobdeck" {
  project        = var.project_id
  location       = var.region
  application_id = "jobdeck-production"
  display_name   = "JobDeck production"

  scope {
    type = "REGIONAL"
  }

  depends_on = [google_apphub_boundary.jobdeck]
}

data "google_apphub_discovered_service" "jobdeck" {
  for_each = merge(
    {
      for name in ["jobdeck-ui", "jobdeck-auth", "jobdeck-job-api", "jobdeck-job-worker", "jobdeck-demo"] :
      name => "//run.googleapis.com/projects/${var.project_id}/locations/${var.region}/services/${name}"
    },
    {
      jobdeck-https              = "//compute.googleapis.com/projects/${var.project_id}/regions/${var.region}/forwardingRules/jobdeck-https"
      jobdeck-public-certificate = "//certificatemanager.googleapis.com/projects/${var.project_id}/locations/${var.region}/certificates/jobdeck-public"
    },
  )

  project     = var.project_id
  location    = var.region
  service_uri = each.value

  depends_on = [google_apphub_boundary.jobdeck]
}

resource "google_apphub_service" "jobdeck" {
  for_each = data.google_apphub_discovered_service.jobdeck

  project            = var.project_id
  location           = google_apphub_application.jobdeck.location
  application_id     = google_apphub_application.jobdeck.application_id
  service_id         = each.key
  discovered_service = each.value.name
}
