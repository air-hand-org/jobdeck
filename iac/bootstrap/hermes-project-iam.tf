resource "google_project_iam_custom_role" "hermes_project_iam_policy_reader" {
  project     = var.project_id
  role_id     = "hermesProjectIamPolicyReader"
  title       = "Hermes Project IAM Policy Reader"
  description = "Read the IAM policy of the JobDeck project."
  permissions = [
    "resourcemanager.projects.getIamPolicy",
  ]
}

resource "google_project_iam_member" "hermes_project_iam_policy_reader" {
  project = var.project_id
  role    = google_project_iam_custom_role.hermes_project_iam_policy_reader.name
  member  = google_service_account.hermes_agent.member
}
