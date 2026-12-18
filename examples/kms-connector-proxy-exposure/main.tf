# kms-connector proxy exposure example

module "kms_connector_proxy_exposure" {
  source = "../../modules/kms-connector-proxy-exposure"

  name            = var.name
  domain_name     = var.domain_name
  route53_zone_id = var.route53_zone_id
  vpc_id          = var.vpc_id
  subnet_ids      = var.subnet_ids

  allowed_ipv4_addresses = var.allowed_ipv4_addresses

  namespace    = var.namespace
  service_name = var.service_name

  proxy_rate_limit_per_second = var.proxy_rate_limit_per_second
  rate_limit_action           = var.rate_limit_action

  enable_waf_metrics = var.enable_waf_metrics
  enable_access_logs = var.enable_access_logs
  enable_waf_logs    = var.enable_waf_logs
  log_destination    = var.log_destination
  log_retention_days = var.log_retention_days

  tags = var.common_tags
}
