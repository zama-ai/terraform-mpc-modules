module "core" {
  source = "../proxy-exposure"

  name                                  = var.name
  domain_name                           = var.domain_name
  route53_zone_id                       = var.route53_zone_id
  vpc_id                                = var.vpc_id
  subnet_ids                            = var.subnet_ids
  allowed_ipv4_addresses                = var.allowed_ipv4_addresses
  namespace                             = var.namespace
  service_name                          = var.service_name
  manage_namespace_readiness_gate_label = var.manage_namespace_readiness_gate_label

  proxy_description  = "kms-connector proxy"
  client_description = "relayers"

  # Container ports of the kms-connector chart (kmsConnectorProxy.ports.https and .monitoring).
  # The Service exposes them under the same numbers.
  proxy_port        = 8443
  health_check_port = 9100
  health_check_path = "/healthz"

  # Above the endpoint's 30 s answer time and the relayer's 10 s idle close,
  # below the proxy's 60 s keep-alive.
  idle_timeout = 45

  # 70 s for in-flight answers plus the proxy's 10 s shutdown delay.
  deregistration_delay = 80

  # The proxy's four routes.
  allowed_routes = [
    { method = "POST", path_regex = "^/v1/(public|user|pad)-decrypt$" },
    { method = "GET", path = "/version" },
  ]

  rate_limited_error_code = "rate_limited"

  # The proxy accepts bodies larger than the 8 KB the WAF inspects on an ALB.
  common_rule_set_rules_to_count = ["SizeRestrictions_BODY"]

  proxy_rate_limit_per_second = var.proxy_rate_limit_per_second
  proxy_replicas              = var.proxy_replicas
  signers_per_ip              = var.signers_per_ip
  rate_limit_action           = var.rate_limit_action
  common_rule_set_action      = var.common_rule_set_action

  enable_waf_metrics        = var.enable_waf_metrics
  enable_access_logs        = var.enable_access_logs
  enable_waf_logs           = var.enable_waf_logs
  log_destination           = var.log_destination
  log_retention_days        = var.log_retention_days
  force_destroy_log_buckets = var.force_destroy_log_buckets

  enable_alarms                        = var.enable_alarms
  alarm_actions                        = var.alarm_actions
  waf_blocked_requests_alarm_threshold = var.waf_blocked_requests_alarm_threshold
  alb_5xx_alarm_threshold              = var.alb_5xx_alarm_threshold

  tags = var.tags
}

# The resources moved to the core module; existing exposures keep them.
moved {
  from = aws_acm_certificate.this
  to   = module.core.aws_acm_certificate.this
}

moved {
  from = aws_route53_record.certificate_validation
  to   = module.core.aws_route53_record.certificate_validation
}

moved {
  from = aws_acm_certificate_validation.this
  to   = module.core.aws_acm_certificate_validation.this
}

moved {
  from = aws_s3_bucket.logs
  to   = module.core.aws_s3_bucket.logs
}

moved {
  from = aws_s3_bucket_public_access_block.logs
  to   = module.core.aws_s3_bucket_public_access_block.logs
}

moved {
  from = aws_s3_bucket_server_side_encryption_configuration.logs
  to   = module.core.aws_s3_bucket_server_side_encryption_configuration.logs
}

moved {
  from = aws_s3_bucket_lifecycle_configuration.logs
  to   = module.core.aws_s3_bucket_lifecycle_configuration.logs
}

moved {
  from = aws_s3_bucket_policy.logs
  to   = module.core.aws_s3_bucket_policy.logs
}

moved {
  from = aws_security_group.alb
  to   = module.core.aws_security_group.alb
}

moved {
  from = aws_vpc_security_group_ingress_rule.alb_https
  to   = module.core.aws_vpc_security_group_ingress_rule.alb_https
}

moved {
  from = aws_vpc_security_group_egress_rule.alb_to_proxy
  to   = module.core.aws_vpc_security_group_egress_rule.alb_to_proxy
}

moved {
  from = aws_lb.this
  to   = module.core.aws_lb.this
}

moved {
  from = aws_cloudwatch_log_group.logs
  to   = module.core.aws_cloudwatch_log_group.logs
}

moved {
  from = aws_cloudwatch_log_delivery_source.alb
  to   = module.core.aws_cloudwatch_log_delivery_source.alb
}

moved {
  from = aws_cloudwatch_log_delivery_destination.alb
  to   = module.core.aws_cloudwatch_log_delivery_destination.alb
}

moved {
  from = aws_cloudwatch_log_delivery.alb
  to   = module.core.aws_cloudwatch_log_delivery.alb
}

moved {
  from = aws_lb_target_group.this
  to   = module.core.aws_lb_target_group.this
}

moved {
  from = aws_lb_listener.https
  to   = module.core.aws_lb_listener.https
}

moved {
  from = aws_route53_record.this
  to   = module.core.aws_route53_record.this
}

moved {
  from = aws_wafv2_web_acl.this
  to   = module.core.aws_wafv2_web_acl.this
}

moved {
  from = aws_wafv2_web_acl_association.this
  to   = module.core.aws_wafv2_web_acl_association.this
}

moved {
  from = aws_wafv2_web_acl_logging_configuration.this
  to   = module.core.aws_wafv2_web_acl_logging_configuration.this
}

moved {
  from = aws_cloudwatch_metric_alarm.waf_blocked_requests
  to   = module.core.aws_cloudwatch_metric_alarm.waf_blocked_requests
}

moved {
  from = aws_cloudwatch_metric_alarm.alb_5xx
  to   = module.core.aws_cloudwatch_metric_alarm.alb_5xx
}

moved {
  from = aws_cloudwatch_metric_alarm.no_healthy_target
  to   = module.core.aws_cloudwatch_metric_alarm.no_healthy_target
}

moved {
  from = kubernetes_labels.readiness_gate
  to   = module.core.kubernetes_labels.readiness_gate
}

moved {
  from = kubernetes_manifest.target_group_binding
  to   = module.core.kubernetes_manifest.target_group_binding
}
