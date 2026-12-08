variable "hermes_log_federation" {
  description = "Verified public CA certificates for Hermes X.509 federation. Null disables federated impersonation of hermes-agent."
  type = object({
    root_ca_pem         = string
    intermediate_ca_pem = string
  })
  default  = null
  nullable = true

  validation {
    condition = var.hermes_log_federation == null ? true : (
      alltrue([
        for pem in [var.hermes_log_federation.root_ca_pem, var.hermes_log_federation.intermediate_ca_pem] :
        can(regex("^-----BEGIN CERTIFICATE-----[\\r\\n]+[A-Za-z0-9+/=\\r\\n]+-----END CERTIFICATE-----$", trimspace(pem)))
      ])
    )
    error_message = "Supply one PEM certificate per CA."
  }
}

locals {
  hermes_log_federation_enabled = var.hermes_log_federation != null
  hermes_spiffe_id              = "spiffe://home.lan/hermes"
}

resource "google_iam_workload_identity_pool" "hermes_logs" {
  count = local.hermes_log_federation_enabled ? 1 : 0

  project                   = var.project_id
  workload_identity_pool_id = "hermes-logs"
  display_name              = "Hermes Agent federation"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_iam_workload_identity_pool_provider" "hermes_x509" {
  count = local.hermes_log_federation_enabled ? 1 : 0

  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.hermes_logs[count.index].workload_identity_pool_id
  workload_identity_pool_provider_id = "hermes-x509"
  display_name                       = "Hermes X.509"
  attribute_mapping                  = { "google.subject" = "assertion.san.uri" }
  attribute_condition                = "assertion.san.uri == ${jsonencode(local.hermes_spiffe_id)}"

  x509 {
    trust_store {
      trust_anchors {
        pem_certificate = trimspace(var.hermes_log_federation.root_ca_pem)
      }
      intermediate_cas {
        pem_certificate = trimspace(var.hermes_log_federation.intermediate_ca_pem)
      }
    }
  }
}

resource "google_service_account_iam_member" "hermes_x509" {
  count = local.hermes_log_federation_enabled ? 1 : 0

  service_account_id = google_service_account.hermes_agent.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.hermes_logs[count.index].name}/subject/${local.hermes_spiffe_id}"
}
