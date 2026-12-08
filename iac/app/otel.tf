locals {
  # Google-Built OpenTelemetry Collector 0.166.0.
  otel_collector_image    = "us-docker.pkg.dev/cloud-ops-agents-artifacts/google-cloud-opentelemetry-collector/otelcol-google@sha256:0636f9e9b777de1ac52107ee3d527ba01ac58667b609638cccaa80d7e9c916f8"
  otel_collector_config   = file("${path.module}/otel-collector.yaml")
  otel_collector_endpoint = "http://127.0.0.1:4317"
}
