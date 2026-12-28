locals {
  # Google-Built OpenTelemetry Collector 0.166.0.
  otel_collector_image    = "us-docker.pkg.dev/cloud-ops-agents-artifacts/google-cloud-opentelemetry-collector/otelcol-google@sha256:0636f9e9b777de1ac52107ee3d527ba01ac58667b609638cccaa80d7e9c916f8"
  otel_collector_config   = file("${path.module}/otel-collector.yaml")
  otel_collector_endpoint = "http://127.0.0.1:4317"

  otel_base    = yamldecode(local.otel_collector_config)
  otel_browser = yamldecode(file("${path.module}/otel-browser-metrics.yaml"))
  otel_ui_config = yamlencode(merge(local.otel_base, {
    processors = merge(local.otel_base.processors, local.otel_browser.processors)
    exporters  = merge(local.otel_base.exporters, local.otel_browser.exporters)
    service = merge(local.otel_base.service, {
      pipelines = merge({ traces = local.otel_base.service.pipelines.traces }, local.otel_browser.service.pipelines)
    })
  }))
}
