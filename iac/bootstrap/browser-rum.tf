locals {
  browser_rum_metrics = [
    { name = "ttfb", title = "Time to first byte", unit = "ms" },
    { name = "fcp", title = "First contentful paint", unit = "ms" },
    { name = "dom_content_loaded", title = "DOMContentLoaded", unit = "ms" },
    { name = "assets_duration", title = "Document asset fetch duration", unit = "ms" },
    { name = "assets_transfer_size", title = "Document asset transfer size", unit = "By" },
    { name = "lcp", title = "Largest contentful paint", unit = "ms" },
    { name = "inp", title = "Interaction to next paint", unit = "ms" },
    { name = "cls", title = "Cumulative layout shift", unit = "1" },
    { name = "wasm_startup", title = "WASM startup to interactive", unit = "ms" },
    { name = "wasm_assets_duration", title = "WASM asset fetch duration", unit = "ms" },
    { name = "wasm_assets_transfer_size", title = "WASM asset transfer size", unit = "By" },
    { name = "wasm_assets_cache_hit_ratio", title = "WASM asset cache hit ratio", unit = "1" },
  ]
  browser_rum_selectors = "monitored_resource=\"prometheus_target\",project_id=\"${var.project_id}\",location=\"${var.region}\",job=\"jobdeck-ui\""
  browser_rum_series    = [for metric in local.browser_rum_metrics : "jobdeck_browser_${metric.name}"]
  browser_rum_count = [for series in local.browser_rum_series :
    "sum by (page, auth, cache) (increase(${series}_count{${local.browser_rum_selectors}}[30m]))"
  ]
  browser_rum_buckets = [for series in local.browser_rum_series :
    "sum by (page, auth, cache, le) (rate(${series}_bucket{${local.browser_rum_selectors}}[30m]))"
  ]

  browser_rum_tiles = flatten([for i, metric in local.browser_rum_metrics : [
    {
      xPos = 0, yPos = 3 + i * 4, width = 8, height = 4
      widget = {
        title = "${metric.title} · p75 / p95"
        xyChart = {
          yAxis = { label = metric.unit, scale = "LINEAR" }
          dataSets = [for percentile in [75, 95] : {
            legendTemplate     = "p${percentile} · $${page} / $${auth} / $${cache}"
            minAlignmentPeriod = "60s"
            plotType           = "LINE"
            timeSeriesQuery = {
              prometheusQuery = "histogram_quantile(${percentile / 100}, ${local.browser_rum_buckets[i]})"
              unitOverride    = metric.unit
            }
          }]
        }
      }
    },
    {
      xPos = 8, yPos = 3 + i * 4, width = 4, height = 4
      widget = {
        title = "${metric.title} · samples"
        xyChart = {
          yAxis = { label = "Samples / 30 min", scale = "LINEAR" }
          dataSets = [{
            legendTemplate     = "$${page} / $${auth} / $${cache}"
            minAlignmentPeriod = "60s"
            plotType           = "LINE"
            timeSeriesQuery    = { prometheusQuery = local.browser_rum_count[i], unitOverride = "1" }
          }]
        }
      }
    },
  ]])
}

resource "google_monitoring_dashboard" "browser_rum" {
  project = var.project_id
  dashboard_json = jsonencode({
    displayName = "JobDeck — Browser performance"
    mosaicLayout = {
      columns = 12
      tiles = concat([{
        xPos = 0, yPos = 0, width = 12, height = 3
        widget = {
          title = "How to read this dashboard"
          text = {
            format  = "MARKDOWN"
            content = <<-EOT
              Rolling 30-minute histogram estimates, split by page, authentication and browser cache category. Check the observation counts when interpreting percentiles; sample counts can be fractional because PromQL extrapolates counter increases. Gaps are not zero: not all metrics are available on every load (e.g. INP requires interaction).

              WASM startup covers successful interactive starts only. Browser reports are untrusted; use these charts for performance investigation, not SLOs or autoscaling.
            EOT
          }
        }
      }], local.browser_rum_tiles)
    }
  })

  depends_on = [google_project_service.required["monitoring.googleapis.com"]]
}

resource "google_project_iam_member" "browser_metric_writer" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = google_service_account.runtime["ui"].member

  depends_on = [google_project_service.required["monitoring.googleapis.com"]]
}
