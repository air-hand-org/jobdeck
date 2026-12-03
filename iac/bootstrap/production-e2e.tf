locals {
  production_e2e_repository  = "jobdeck"
  production_e2e_environment = "production-e2e"
}

resource "github_repository_environment" "production_e2e" {
  repository  = local.production_e2e_repository
  environment = local.production_e2e_environment

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "production_e2e_main" {
  repository     = local.production_e2e_repository
  environment    = github_repository_environment.production_e2e.environment
  branch_pattern = "main"
}

resource "google_iam_workload_identity_pool" "production_e2e" {
  project                   = var.project_id
  workload_identity_pool_id = "jobdeck-production-e2e"
  display_name              = "Jobdeck production E2E"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_iam_workload_identity_pool_provider" "production_e2e" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.production_e2e.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  attribute_mapping                  = { "google.subject" = "assertion.sub" }
  attribute_condition = join(" && ", [
    "assertion.repository_id == '1266171549'",
    "assertion.repository_owner_id == '139471655'",
    "assertion.ref == 'refs/heads/main'",
    "assertion.event_name == 'push'",
    "assertion.workflow_ref == 'air-hand-org/jobdeck/.github/workflows/deploy.yaml@refs/heads/main'",
    "assertion.environment == '${local.production_e2e_environment}'",
  ])

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "production_e2e" {
  project      = var.project_id
  account_id   = "jobdeck-production-e2e"
  display_name = "Jobdeck production browser smoke test"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_service_account_iam_member" "production_e2e_wif" {
  service_account_id = google_service_account.production_e2e.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.production_e2e.name}/subject/repo:air-hand-org/jobdeck:environment:${local.production_e2e_environment}"

  depends_on = [google_iam_workload_identity_pool_provider.production_e2e]
}

resource "google_secret_manager_secret_iam_member" "production_e2e" {
  secret_id = google_secret_manager_secret.application["test-user-client-secret"].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.production_e2e.email}"
}

resource "google_storage_bucket" "production_e2e_traces" {
  project                     = var.project_id
  name                        = "${var.project_id}-production-e2e-traces"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      age = 3
    }
  }
}

resource "google_storage_bucket_iam_member" "production_e2e_upload" {
  bucket = google_storage_bucket.production_e2e_traces.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.production_e2e.email}"
}

resource "github_actions_environment_variable" "production_e2e" {
  for_each = {
    E2E_PROJECT_ID                 = var.project_id
    E2E_WORKLOAD_IDENTITY_PROVIDER = google_iam_workload_identity_pool_provider.production_e2e.name
    E2E_SERVICE_ACCOUNT            = google_service_account.production_e2e.email
    E2E_TRACE_BUCKET               = google_storage_bucket.production_e2e_traces.name
    E2E_UI_ORIGIN                  = "https://${trimsuffix(var.app_dns_name, ".")}"
  }

  repository    = local.production_e2e_repository
  environment   = github_repository_environment.production_e2e.environment
  variable_name = each.key
  value         = each.value
}
