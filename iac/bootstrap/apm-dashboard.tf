locals {
  apm_services = [
    { title = "UI", name = "jobdeck-ui" },
    { title = "Auth", name = "jobdeck-auth" },
    { title = "Job API", name = "jobdeck-job-api" },
    { title = "Worker", name = "jobdeck-job-worker" },
    { title = "Demo", name = "jobdeck-demo" },
  ]
  apm_rows = concat([{
    title = "Service overview"
    name  = join("|", local.apm_services[*].name)
  }], local.apm_services)

  apm_selectors = [for row in local.apm_rows : join(",", [
    "monitored_resource=\"cloud_run_revision\"",
    "project_id=\"${var.project_id}\"",
    "location=\"${var.region}\"",
    "service_name=~\"${row.name}\"",
  ])]
  apm_request_rates = [for labels in local.apm_selectors :
    "sum by (service_name) (rate({__name__=\"run.googleapis.com/request_count\",${labels}}[10m]))"
  ]
  apm_error_rates = [for labels in local.apm_selectors :
    "sum by (service_name) (rate({__name__=\"run.googleapis.com/request_count\",${labels},response_code_class=\"5xx\"}[10m]))"
  ]
  apm_latency_buckets = [for labels in local.apm_selectors :
    "sum by (service_name, le) (rate({__name__=\"run.googleapis.com/request_latencies_bucket\",${labels}}[10m]))"
  ]

  sql_selector = join(",", [
    "monitored_resource=\"cloudsql_database\"",
    "project_id=\"${var.project_id}\"",
    "database_id=\"${var.project_id}:jobdeck-postgres\"",
  ])
  sql_charts = [
    {
      title   = "CPU"
      axis    = "%"
      unit    = "%"
      queries = [{ legend = "CPU", query = "100 * {__name__=\"cloudsql.googleapis.com/database/cpu/utilization\",${local.sql_selector}}" }]
    },
    {
      title = "Memory"
      axis  = "%"
      unit  = "%"
      queries = [
        { legend = "Utilization", query = "100 * {__name__=\"cloudsql.googleapis.com/database/memory/utilization\",${local.sql_selector}}" },
        { legend = "$${component}", query = "{__name__=\"cloudsql.googleapis.com/database/memory/components\",${local.sql_selector}}" },
      ]
    },
    {
      title   = "Connections by database"
      axis    = "Connections"
      unit    = "1"
      queries = [{ legend = "$${database}", query = "{__name__=\"cloudsql.googleapis.com/database/postgresql/num_backends\",${local.sql_selector}}" }]
    },
    {
      title   = "Disk usage"
      axis    = "%"
      unit    = "%"
      queries = [{ legend = "Disk", query = "100 * {__name__=\"cloudsql.googleapis.com/database/disk/utilization\",${local.sql_selector}}" }]
    },
  ]

  apm_charts = [for i, row in local.apm_rows : [
    {
      title   = "Throughput"
      axis    = "Requests/min"
      unit    = "{request}/min"
      queries = [{ legend = i == 0 ? "$${service_name}" : "Requests", query = "60 * ${local.apm_request_rates[i]}" }]
    },
    {
      title = "HTTP 5xx rate"
      axis  = "% of requests"
      unit  = "%"
      # Show 0% only when requests were observed; idle services have no rate.
      queries = [{ legend = i == 0 ? "$${service_name}" : "HTTP 5xx", query = "100 * (${local.apm_error_rates[i]} or (0 * ${local.apm_request_rates[i]})) / (${local.apm_request_rates[i]} > 0)" }]
    },
    {
      title = i == 0 ? "Container latency · p95" : "Container latency · p50 / p95"
      axis  = "Milliseconds"
      unit  = "ms"
      queries = [for percentile in(i == 0 ? [95] : [50, 95]) : {
        legend = i == 0 ? "$${service_name}" : "p${percentile}"
        query  = "histogram_quantile(${percentile / 100}, ${local.apm_latency_buckets[i]})"
      }]
    },
  ]]
}

moved {
  from = google_monitoring_dashboard.observability_trial
  to   = google_monitoring_dashboard.production_apm
}

resource "google_monitoring_dashboard" "production_apm" {
  project = var.project_id
  dashboard_json = jsonencode({
    displayName = "JobDeck — Production APM"
    mosaicLayout = {
      columns = 12
      tiles = concat([{
        xPos = 0, yPos = 0, width = 12, height = 3
        widget = {
          title = "How to read this dashboard"
          text = {
            format  = "MARKDOWN"
            content = <<-EOT
              Cloud Run requests reaching containers, over rolling 10-minute windows. Latency excludes startup and is not end-to-end. Gaps can mean no traffic or delayed samples; read percentiles with throughput when traffic is sparse.

              **HTTP 5xx is not application error rate.** It misses gRPC failures returned over HTTP 200. Worker charts describe HTTP delivery to the worker (including Pub/Sub retries), not job success, queue wait, or unique jobs.
            EOT
          }
        }
        }], flatten([for i, charts in concat(local.apm_charts, [local.sql_charts]) : [for j, chart in charts : {
          xPos = j * (12 / length(charts)), yPos = 3 + i * 4, width = 12 / length(charts), height = 4
          widget = {
            title = "${concat(local.apm_rows[*].title, ["Cloud SQL"])[i]} · ${chart.title}"
            xyChart = {
              yAxis = { label = chart.axis, scale = "LINEAR" }
              dataSets = [for series in chart.queries : {
                legendTemplate     = series.legend
                minAlignmentPeriod = "60s"
                plotType           = "LINE"
                timeSeriesQuery    = { prometheusQuery = series.query, unitOverride = chart.unit }
              }]
            }
          }
        }]]), [for i, db in ["ui", "auth", "job"] : {
        xPos = i * 4, yPos = 3 + (length(local.apm_rows) + 1) * 4, width = 4, height = 4
        widget = {
          title = "DB migrations · ${db}-db-migrator · completed executions"
          xyChart = {
            yAxis = { label = "Executions", scale = "LINEAR" }
            dataSets = [{
              legendTemplate     = "$${metric.labels.result}"
              minAlignmentPeriod = "60s"
              plotType           = "STACKED_BAR"
              timeSeriesQuery = {
                timeSeriesFilter = {
                  filter = join(" AND ", [
                    "metric.type=\"run.googleapis.com/job/completed_execution_count\"",
                    "resource.type=\"cloud_run_job\"",
                    "resource.labels.project_id=\"${var.project_id}\"",
                    "resource.labels.location=\"${var.region}\"",
                    "resource.labels.job_name=\"${db}-db-migrator\"",
                  ])
                  aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_SUM" }
                }
              }
            }]
          }
        }
      }])
    }
  })

  depends_on = [google_project_service.required["monitoring.googleapis.com"]]
}