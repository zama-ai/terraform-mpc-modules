# **************************************************************
#  Data sources and derived values
# **************************************************************

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_vpc" "this" {
  id = var.vpc_id
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # Container ports of the kms-connector chart (kmsConnectorProxy.ports.https and .monitoring).
  # The Service exposes them under the same numbers.
  proxy_port        = 8443
  health_check_port = 9100

  # The WAF limit sits above the proxy's own per-signer limit, so an honest caller is slowed
  # by the proxy (429, Retry-After: 1) before its IP is blocked for a whole window.
  waf_rate_limit = 2 * var.proxy_rate_limit_per_second * 60 * var.proxy_replicas * var.signers_per_ip

  vpc_cidr_blocks = [for a in data.aws_vpc.this.cidr_block_associations : a.cidr_block if a.state == "associated"]
  alb_egress_rules = {
    for pair in setproduct(local.vpc_cidr_blocks, [local.proxy_port, local.health_check_port]) :
    "${pair[0]}:${pair[1]}" => { cidr = pair[0], port = pair[1] }
  }

  waf_metrics_enabled = var.enable_waf_metrics || var.enable_alarms

  # WAF requires the aws-waf-logs- prefix for both destinations.
  log_buckets = var.log_destination == "s3" ? merge(
    var.enable_access_logs ? { alb = "${var.name}-alb-logs-${local.account_id}" } : {},
    var.enable_waf_logs ? { waf = "aws-waf-logs-${var.name}-${local.account_id}" } : {},
  ) : {}
  log_groups = var.log_destination == "cloudwatch" ? merge(
    var.enable_access_logs ? { alb = "/aws/vendedlogs/elasticloadbalancing/${var.name}/access" } : {},
    var.enable_waf_logs ? { waf = "aws-waf-logs-${var.name}" } : {},
  ) : {}
  alb_cloudwatch_logs = contains(keys(local.log_groups), "alb")
}

# **************************************************************
#  TLS certificate
# **************************************************************

resource "aws_acm_certificate" "this" {
  domain_name       = var.domain_name
  validation_method = "DNS"
  tags              = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "certificate_validation" {
  for_each = {
    for option in aws_acm_certificate.this.domain_validation_options : option.domain_name => option
    if var.route53_zone_id != null
  }

  zone_id         = var.route53_zone_id
  name            = each.value.resource_record_name
  type            = each.value.resource_record_type
  records         = [each.value.resource_record_value]
  ttl             = 60
  allow_overwrite = true
}

# Without route53_zone_id, this waits for the records created outside the module
# (certificate_validation_records).
resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for record in aws_route53_record.certificate_validation : record.fqdn]
}

# **************************************************************
#  Log buckets (optional)
# **************************************************************

resource "aws_s3_bucket" "logs" {
  for_each = local.log_buckets

  bucket        = each.value
  force_destroy = var.force_destroy_log_buckets
  tags          = var.tags
}

resource "aws_s3_bucket_public_access_block" "logs" {
  for_each = aws_s3_bucket.logs

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ALB access logs only support SSE-S3.
resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.log_retention_days
    }
  }
}

data "aws_iam_policy_document" "alb_logs" {
  count = contains(keys(local.log_buckets), "alb") ? 1 : 0

  statement {
    sid       = "AllowAlbAccessLogDelivery"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs["alb"].arn}/AWSLogs/${local.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["logdelivery.elasticloadbalancing.amazonaws.com"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:elasticloadbalancing:${local.region}:${local.account_id}:loadbalancer/*"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.logs["alb"].arn, "${aws_s3_bucket.logs["alb"].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

data "aws_iam_policy_document" "waf_logs" {
  count = contains(keys(local.log_buckets), "waf") ? 1 : 0

  statement {
    sid       = "AWSLogDeliveryWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs["waf"].arn}/AWSLogs/${local.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }

  statement {
    sid       = "AWSLogDeliveryAclCheck"
    actions   = ["s3:GetBucketAcl", "s3:ListBucket"]
    resources = [aws_s3_bucket.logs["waf"].arn]

    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.logs["waf"].arn, "${aws_s3_bucket.logs["waf"].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id
  policy = each.key == "alb" ? one(data.aws_iam_policy_document.alb_logs[*].json) : one(data.aws_iam_policy_document.waf_logs[*].json)

  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# **************************************************************
#  Application Load Balancer
# **************************************************************

resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "ALB in front of the kms-connector proxy ${var.name}"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "${var.name}-alb" })
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  for_each = var.allowed_ipv4_addresses == null ? toset(["0.0.0.0/0"]) : toset([for ip in var.allowed_ipv4_addresses : "${ip}/32"])

  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from relayers"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  tags              = var.tags
}

resource "aws_vpc_security_group_egress_rule" "alb_to_proxy" {
  for_each = local.alb_egress_rules

  security_group_id = aws_security_group.alb.id
  description       = "kms-connector proxy pods (traffic and health checks)"
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  tags              = var.tags
}

# Relayers reach the proxy from the internet; the web ACL and the proxy's FhevmSig check guard it.
#trivy:ignore:AWS-0053
resource "aws_lb" "this" {
  name               = var.name
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.subnet_ids

  # Above the endpoint's 30 s answer time and the relayer's 10 s idle close,
  # below the proxy's 60 s keep-alive.
  idle_timeout               = 45
  drop_invalid_header_fields = true
  xff_header_processing_mode = "append"

  dynamic "access_logs" {
    for_each = contains(keys(local.log_buckets), "alb") ? [1] : []

    content {
      bucket  = aws_s3_bucket.logs["alb"].id
      enabled = true
    }
  }

  tags = var.tags

  depends_on = [aws_s3_bucket_policy.logs]
}

# ALB access logs to CloudWatch use a vended log delivery, not the S3 access_logs block.
resource "aws_cloudwatch_log_group" "logs" {
  for_each = local.log_groups

  name              = each.value
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_cloudwatch_log_delivery_source" "alb" {
  count = local.alb_cloudwatch_logs ? 1 : 0

  name         = "${var.name}-alb-access"
  log_type     = "ALB_ACCESS_LOGS"
  resource_arn = aws_lb.this.arn
  tags         = var.tags
}

resource "aws_cloudwatch_log_delivery_destination" "alb" {
  count = local.alb_cloudwatch_logs ? 1 : 0

  name          = "${var.name}-alb-access"
  output_format = "json"
  tags          = var.tags

  delivery_destination_configuration {
    destination_resource_arn = aws_cloudwatch_log_group.logs["alb"].arn
  }
}

resource "aws_cloudwatch_log_delivery" "alb" {
  count = local.alb_cloudwatch_logs ? 1 : 0

  delivery_source_name     = aws_cloudwatch_log_delivery_source.alb[0].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.alb[0].arn
  tags                     = var.tags
}

resource "aws_lb_target_group" "this" {
  name             = var.name
  vpc_id           = var.vpc_id
  target_type      = "ip"
  protocol         = "HTTPS"
  protocol_version = "HTTP1"
  port             = local.proxy_port

  # 70 s for in-flight answers plus the proxy's 10 s shutdown delay.
  deregistration_delay = 80

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = tostring(local.health_check_port)
    path                = "/healthz"
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = var.tags
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.this.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }

  tags = var.tags
}

# The name only resolves once the web ACL protects the ALB.
resource "aws_route53_record" "this" {
  count = var.route53_zone_id != null ? 1 : 0

  zone_id = var.route53_zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = false
  }

  depends_on = [aws_wafv2_web_acl_association.this]
}

# **************************************************************
#  WAF
# **************************************************************

# Every rule is a Block or Count rule: a matching Allow rule would end the evaluation
# and skip the rate rule.
resource "aws_wafv2_web_acl" "this" {
  name        = var.name
  description = "kms-connector proxy ${var.name}"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  # Protect FhevmSig in both sampled requests and delivered logs.
  data_protection_config {
    data_protection {
      action = "SUBSTITUTION"

      field {
        field_type = "SINGLE_HEADER"
        field_keys = ["authorization"]
      }
    }
  }

  # Same shape as the proxy's own refusals.
  custom_response_body {
    key          = "rate_limited"
    content_type = "APPLICATION_JSON"
    content = jsonencode({
      code      = "rate_limited"
      message   = "client IP rate limit exceeded"
      retryable = true
    })
  }

  # A blocked route answers in the connector's error shape too, so the relayer logs why instead of a bare 403.
  # `unknown` is an existing connector code, so the relayer needs no change; a retry hits the same rule.
  custom_response_body {
    key          = "route_blocked"
    content_type = "APPLICATION_JSON"
    content = jsonencode({
      code      = "unknown"
      message   = "blocked by the WAF: route not allowed"
      retryable = false
    })
  }

  rule {
    name     = "aws-ip-reputation-list"
    priority = 0

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = local.waf_metrics_enabled
      metric_name                = "${var.name}-ip-reputation-list"
      sampled_requests_enabled   = true
    }
  }

  # Only the proxy's four routes go through.
  rule {
    name     = "block-unexpected-routes"
    priority = 1

    action {
      block {
        custom_response {
          response_code            = 403
          custom_response_body_key = "route_blocked"
        }
      }
    }

    statement {
      not_statement {
        statement {
          or_statement {
            statement {
              and_statement {
                statement {
                  byte_match_statement {
                    search_string         = "POST"
                    positional_constraint = "EXACTLY"

                    field_to_match {
                      method {}
                    }

                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }

                statement {
                  regex_match_statement {
                    regex_string = "^/v1/(public|user|pad)-decrypt$"

                    field_to_match {
                      uri_path {}
                    }

                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }
              }
            }

            statement {
              and_statement {
                statement {
                  byte_match_statement {
                    search_string         = "GET"
                    positional_constraint = "EXACTLY"

                    field_to_match {
                      method {}
                    }

                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }

                statement {
                  byte_match_statement {
                    search_string         = "/version"
                    positional_constraint = "EXACTLY"

                    field_to_match {
                      uri_path {}
                    }

                    text_transformation {
                      priority = 0
                      type     = "NONE"
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = local.waf_metrics_enabled
      metric_name                = "${var.name}-block-unexpected-routes"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "rate-limit-per-ip"
    priority = 2

    action {
      dynamic "count" {
        for_each = var.rate_limit_action == "count" ? [1] : []
        content {}
      }

      dynamic "block" {
        for_each = var.rate_limit_action == "block" ? [1] : []
        content {
          custom_response {
            response_code            = 429
            custom_response_body_key = "rate_limited"

            # The block lifts only when the IP's count over the 60 s window drops.
            response_header {
              name  = "Retry-After"
              value = "60"
            }
          }
        }
      }
    }

    statement {
      rate_based_statement {
        aggregate_key_type    = "IP"
        evaluation_window_sec = 60
        limit                 = local.waf_rate_limit
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = local.waf_metrics_enabled
      metric_name                = "${var.name}-rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "aws-common-rule-set"
    priority = 3

    override_action {
      dynamic "none" {
        for_each = var.common_rule_set_action == "block" ? [1] : []
        content {}
      }

      dynamic "count" {
        for_each = var.common_rule_set_action == "count" ? [1] : []
        content {}
      }
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"

        # The proxy accepts bodies larger than the 8 KB the WAF inspects on an ALB.
        rule_action_override {
          name = "SizeRestrictions_BODY"

          action_to_use {
            count {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = local.waf_metrics_enabled
      metric_name                = "${var.name}-common-rule-set"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = local.waf_metrics_enabled
    metric_name                = var.name
    sampled_requests_enabled   = true
  }

  tags = var.tags
}

resource "aws_wafv2_web_acl_association" "this" {
  resource_arn = aws_lb.this.arn
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}

resource "aws_wafv2_web_acl_logging_configuration" "this" {
  count = var.enable_waf_logs ? 1 : 0

  resource_arn = aws_wafv2_web_acl.this.arn
  log_destination_configs = [
    var.log_destination == "cloudwatch" ? aws_cloudwatch_log_group.logs["waf"].arn : aws_s3_bucket.logs["waf"].arn
  ]

  depends_on = [aws_s3_bucket_policy.logs]
}

# **************************************************************
#  Alarms (optional)
# **************************************************************

resource "aws_cloudwatch_metric_alarm" "waf_blocked_requests" {
  count = var.enable_alarms ? 1 : 0

  alarm_name          = "${var.name}-waf-blocked-requests"
  alarm_description   = "Requests blocked by the web ACL of ${var.name}."
  namespace           = "AWS/WAFV2"
  metric_name         = "BlockedRequests"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.waf_blocked_requests_alarm_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  dimensions = {
    WebACL = aws_wafv2_web_acl.this.name
    Region = local.region
    Rule   = "ALL"
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  count = var.enable_alarms ? 1 : 0

  alarm_name          = "${var.name}-alb-5xx"
  alarm_description   = "5xx answers on ${var.name}, generated by the ALB (e.g. 502 during a proxy rollout) or by the proxy."
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.alb_5xx_alarm_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  metric_query {
    id          = "total"
    expression  = "FILL(elb, 0) + FILL(target, 0)"
    label       = "5xx answers"
    return_data = true
  }

  metric_query {
    id = "elb"

    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_ELB_5XX_Count"
      period      = 300
      stat        = "Sum"

      dimensions = {
        LoadBalancer = aws_lb.this.arn_suffix
      }
    }
  }

  metric_query {
    id = "target"

    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 300
      stat        = "Sum"

      dimensions = {
        LoadBalancer = aws_lb.this.arn_suffix
      }
    }
  }

  tags = var.tags
}

# HealthyHostCount rather than UnHealthyHostCount: it also fires when no target is registered.
resource "aws_cloudwatch_metric_alarm" "no_healthy_target" {
  count = var.enable_alarms ? 1 : 0

  alarm_name          = "${var.name}-no-healthy-target"
  alarm_description   = "No healthy kms-connector proxy behind ${var.name}."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HealthyHostCount"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  comparison_operator = "LessThanThreshold"
  threshold           = 1
  treat_missing_data  = "breaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  dimensions = {
    LoadBalancer = aws_lb.this.arn_suffix
    TargetGroup  = aws_lb_target_group.this.arn_suffix
  }

  tags = var.tags
}

# **************************************************************
#  Kubernetes binding
# **************************************************************

# The AWS Load Balancer Controller injects readiness gates into new pods of this namespace,
# so a rollout waits for the ALB to see new pods as healthy.
resource "kubernetes_labels" "readiness_gate" {
  count = var.manage_namespace_readiness_gate_label ? 1 : 0

  api_version = "v1"
  kind        = "Namespace"

  metadata {
    name = var.namespace
  }

  labels = {
    "elbv2.k8s.aws/pod-readiness-gate-inject" = "enabled"
  }
}

# The AWS Load Balancer Controller registers the proxy pods in the target group and opens
# the pods' security group to the ALB on the traffic and health check ports.
resource "kubernetes_manifest" "target_group_binding" {
  manifest = {
    apiVersion = "elbv2.k8s.aws/v1beta1"
    kind       = "TargetGroupBinding"

    metadata = {
      name      = var.name
      namespace = var.namespace
    }

    spec = {
      targetGroupARN = aws_lb_target_group.this.arn
      targetType     = "ip"

      serviceRef = {
        name = var.service_name
        port = local.proxy_port
      }

      networking = {
        ingress = [
          {
            from = [
              {
                securityGroup = {
                  groupID = aws_security_group.alb.id
                }
              }
            ]
            ports = [
              {
                protocol = "TCP"
                port     = local.proxy_port
              },
              {
                protocol = "TCP"
                port     = local.health_check_port
              }
            ]
          }
        ]
      }
    }
  }
}
