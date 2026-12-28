mock_provider "google" {}
mock_provider "github" {}

run "browser_rum_dashboard" {
  command = plan

  plan_options {
    # Unrelated baseline import blocks cannot run with mock providers.
    target = [google_monitoring_dashboard.browser_rum]
  }

  variables {
    project_id = "jobdeck-test"
  }

  assert {
    condition     = length(jsondecode(google_monitoring_dashboard.browser_rum.dashboard_json).mosaicLayout.tiles) == 25
    error_message = "The dashboard must contain the guide and both charts for each of the twelve histograms."
  }

  assert {
    condition = alltrue(flatten([
      for tile in jsondecode(google_monitoring_dashboard.browser_rum.dashboard_json).mosaicLayout.tiles : [
        for series in try(tile.widget.xyChart.dataSets, []) :
        strcontains(series.timeSeriesQuery.prometheusQuery, "page, auth, cache") &&
        strcontains(series.timeSeriesQuery.prometheusQuery, "project_id=\"${var.project_id}\"") &&
        strcontains(series.timeSeriesQuery.prometheusQuery, "location=\"${var.region}\"") &&
        strcontains(series.timeSeriesQuery.prometheusQuery, "job=\"jobdeck-ui\"") &&
        !strcontains(series.timeSeriesQuery.prometheusQuery, "monitored_resource")
      ]
    ]))
    error_message = "Every RUM series must filter by project, location and UI job without an explicit monitored_resource matcher, and retain page, authentication and cache categories."
  }

  assert {
    condition = alltrue([for i, series in local.browser_rum_series : (
      alltrue([for j, p in ["0.75", "0.95"] :
        startswith(local.browser_rum_tiles[2 * i].widget.xyChart.dataSets[j].timeSeriesQuery.prometheusQuery, "histogram_quantile(${p}, sum by (page, auth, cache, le) (rate(${series}_bucket{")
      ]) && strcontains(local.browser_rum_tiles[2 * i + 1].widget.xyChart.dataSets[0].timeSeriesQuery.prometheusQuery, "increase(${series}_count{")
    )])
    error_message = "Compute each percentile from aggregated buckets and samples from the matching histogram counter."
  }
}
