# Keep publishing isolated from the shared deployer and sibling publisher pools.
resource "google_iam_workload_identity_pool" "admin_ui_publisher" {
  project                   = var.project_id
  workload_identity_pool_id = "jobdeck-admin-ui-publish"
  display_name              = "JobDeck admin UI publishing"
  description               = "Dedicated trust boundary for jobdeck-admin-ui image publication."

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_iam_workload_identity_pool_provider" "admin_ui_publisher" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.admin_ui_publisher.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "JobDeck admin UI GitHub Actions"

  attribute_mapping = {
    "google.subject"        = "assertion.sub"
    "attribute.environment" = "'environment' in assertion ? assertion.environment : ''"
  }

  attribute_condition = join(" && ", [
    "assertion.repository_id == '1501530396'",
    "assertion.repository_owner_id == '139471655'",
    "assertion.event_name == 'release'",
  ])

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "admin_ui_publisher" {
  project      = var.project_id
  account_id   = "jobdeck-admin-ui-publisher"
  display_name = "JobDeck admin UI image publisher"
  description  = "Publishes images only to the jobdeck-admin-ui Artifact Registry repository."

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_artifact_registry_repository_iam_member" "admin_ui_publisher" {
  project    = var.project_id
  location   = google_artifact_registry_repository.service["admin_ui"].location
  repository = google_artifact_registry_repository.service["admin_ui"].repository_id
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.admin_ui_publisher.email}"
}

resource "google_service_account_iam_member" "admin_ui_publisher_wif" {
  service_account_id = google_service_account.admin_ui_publisher.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.admin_ui_publisher.name}/attribute.environment/${github_repository_environment.admin_ui_production.environment}"
}
