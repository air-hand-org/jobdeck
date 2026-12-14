resource "github_repository" "ui" {
  name         = "jobdeck-ui"
  visibility   = "public"
  has_issues   = true
  has_projects = true
  has_wiki     = true

  has_discussions             = false
  allow_merge_commit          = false
  allow_squash_merge          = true
  allow_rebase_merge          = false
  allow_auto_merge            = true
  allow_update_branch         = false
  delete_branch_on_merge      = true
  web_commit_signoff_required = false

  squash_merge_commit_title = "PR_TITLE"

  auto_init = true

  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "github_branch" "ui_main" {
  repository = github_repository.ui.name
  branch     = "main"
}

resource "github_branch_default" "ui_default" {
  repository = github_repository.ui.name
  branch     = github_branch.ui_main.branch
}

import {
  to = github_repository_pages.ui
  id = "jobdeck-ui"
}

resource "github_repository_pages" "ui" {
  repository = github_repository.ui.name
  build_type = "workflow"
}

import {
  to = github_repository_environment.ui_pages
  id = "jobdeck-ui:github-pages"
}

resource "github_repository_environment" "ui_pages" {
  repository          = github_repository.ui.name
  environment         = "github-pages"
  prevent_self_review = false

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

import {
  to = github_repository_environment_deployment_policy.ui_pages_main
  id = "jobdeck-ui:github-pages:70832782"
}

resource "github_repository_environment_deployment_policy" "ui_pages_main" {
  repository     = github_repository.ui.name
  environment    = github_repository_environment.ui_pages.environment
  branch_pattern = "main"
}

resource "github_repository_ruleset" "ui_main" {
  repository  = github_repository.ui.name
  name        = "main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 0
      dismiss_stale_reviews_on_push     = false
      require_code_owner_review         = false
      require_last_push_approval        = false
      required_review_thread_resolution = false
      # GitHub's "require additional approval for un-attributed changes"
      # setting is enabled on this ruleset, but provider v6.13 does not expose
      # it. It remains configured in GitHub until the provider supports it.
      allowed_merge_methods = ["merge", "squash", "rebase"]
    }

    merge_queue {
      check_response_timeout_minutes    = 60
      grouping_strategy                 = "ALLGREEN"
      max_entries_to_build              = 5
      max_entries_to_merge              = 1
      merge_method                      = "SQUASH"
      min_entries_to_merge              = 1
      min_entries_to_merge_wait_minutes = 5
    }

    required_status_checks {
      strict_required_status_checks_policy = true
      do_not_enforce_on_create             = false

      required_check {
        context        = "check-result"
        integration_id = data.github_app.github_actions.id
      }
    }
  }
}

resource "github_repository_ruleset" "ui_release_tag" {
  repository  = github_repository.ui.name
  name        = "release-tag"
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/v*.*.*"]
      exclude = []
    }
  }

  bypass_actors {
    actor_id    = local.release_app_integration_id
    actor_type  = "Integration"
    bypass_mode = "exempt"
  }

  rules {
    creation         = true
    update           = true
    deletion         = true
    non_fast_forward = true
  }
}

resource "github_repository_environment" "ui_production" {
  repository          = github_repository.ui.name
  environment         = "production"
  prevent_self_review = false

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "ui_production_release_tag" {
  repository  = github_repository.ui.name
  environment = github_repository_environment.ui_production.environment
  tag_pattern = "v*.*.*"
}

resource "github_actions_environment_variable" "ui_production" {
  for_each = {
    GCP_PROJECT_ID                 = data.google_project.current.project_id
    GCP_SERVICE_ACCOUNT            = google_service_account.ui_publisher.email
    GCP_WORKLOAD_IDENTITY_PROVIDER = google_iam_workload_identity_pool_provider.ui_publisher.name
  }

  repository    = github_repository.ui.name
  environment   = github_repository_environment.ui_production.environment
  variable_name = each.key
  value         = each.value
}
