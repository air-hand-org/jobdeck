locals {
  runtime_service_accounts    = data.terraform_remote_state.bootstrap.outputs.runtime_service_accounts
  application_secrets         = data.terraform_remote_state.bootstrap.outputs.application_secrets
  pubsub_push_service_account = data.terraform_remote_state.bootstrap.outputs.pubsub_push_service_account

  production = yamldecode(file("${path.module}/../../environments/production.yaml"))

  images = {
    for name, image in local.production.images :
    replace(name, "-", "_") => "${local.production.registry}/${image.repository}/${image.name}:v${image.version}"
  }
}
