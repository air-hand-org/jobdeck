# One document for admin-ui and all participating services.
resource "google_storage_bucket" "feature_flags" {
  project                     = var.project_id
  name                        = "${var.project_id}-feature-flags"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      with_state                 = "ARCHIVED"
      days_since_noncurrent_time = 30
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_storage_bucket_object" "feature_flags" {
  bucket       = google_storage_bucket.feature_flags.name
  name         = "flags.json"
  content_type = "application/json"
  content = jsonencode({
    flags = {
      "demo-hello-enabled" = {
        state          = "ENABLED"
        variants       = { on = true, off = false }
        defaultVariant = "off"
      }
    }
  })

  # Bootstrap creates the document; operators own its contents and metadata.
  lifecycle {
    ignore_changes  = all
    prevent_destroy = true
  }
}

resource "google_storage_bucket_iam_member" "demo_flags_reader" {
  bucket = google_storage_bucket.feature_flags.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.runtime["demo"].email}"

  condition {
    title      = "Read only the shared flag document"
    expression = "resource.name == 'projects/_/buckets/${google_storage_bucket.feature_flags.name}/objects/flags.json'"
  }
}

# Object writes are Data Access events. Audit configuration is project-wide,
# not bucket-scoped; avoid logging polling reads.
resource "google_project_iam_audit_config" "storage" {
  project = var.project_id
  service = "storage.googleapis.com"

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
