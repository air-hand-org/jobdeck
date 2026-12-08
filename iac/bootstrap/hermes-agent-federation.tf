locals {
  hermes_root_ca_path             = "${path.module}/certs/hermes/root_ca.crt"
  hermes_intermediate_ca_path     = "${path.module}/certs/hermes/intermediate_ca.crt"
  hermes_agent_federation_enabled = fileexists(local.hermes_root_ca_path) && fileexists(local.hermes_intermediate_ca_path)
  hermes_spiffe_id                = "spiffe://home.lan/hermes"
}

resource "google_iam_workload_identity_pool" "hermes_agent" {
  count = local.hermes_agent_federation_enabled ? 1 : 0

  project                   = var.project_id
  workload_identity_pool_id = "hermes-agent"
  display_name              = "Hermes Agent federation"

  depends_on = [google_project_service.required["iam.googleapis.com"]]
}

resource "google_iam_workload_identity_pool_provider" "hermes_agent_x509" {
  count = local.hermes_agent_federation_enabled ? 1 : 0

  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.hermes_agent[count.index].workload_identity_pool_id
  workload_identity_pool_provider_id = "hermes-agent-x509"
  display_name                       = "Hermes Agent X.509"
  attribute_mapping                  = { "google.subject" = "assertion.san.uri" }
  attribute_condition                = "assertion.san.uri == ${jsonencode(local.hermes_spiffe_id)}"

  x509 {
    trust_store {
      trust_anchors {
        pem_certificate = local.hermes_agent_federation_enabled ? trimspace(file(local.hermes_root_ca_path)) : null
      }
      intermediate_cas {
        pem_certificate = local.hermes_agent_federation_enabled ? trimspace(file(local.hermes_intermediate_ca_path)) : null
      }
    }
  }

  lifecycle {
    precondition {
      condition = alltrue([
        for path in [local.hermes_root_ca_path, local.hermes_intermediate_ca_path] :
        can(regex("^-----BEGIN CERTIFICATE-----[\\r\\n]+[A-Za-z0-9+/=\\r\\n]+-----END CERTIFICATE-----$", trimspace(file(path))))
      ])
      error_message = "Supply exactly one PEM certificate per Hermes Agent CA file, without private keys or other material."
    }
  }
}

resource "google_service_account_iam_member" "hermes_agent_x509" {
  count = local.hermes_agent_federation_enabled ? 1 : 0

  service_account_id = google_service_account.hermes_agent.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.hermes_agent[count.index].name}/subject/${local.hermes_spiffe_id}"
}
