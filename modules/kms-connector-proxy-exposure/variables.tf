variable "name" {
  description = "Name of the ALB, target group, web ACL, security group and TargetGroupBinding. Also used in the log bucket names, so it must be unique in the AWS account."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.name))
    error_message = "name must be 1-32 lowercase alphanumeric characters or hyphens, and must not start or end with a hyphen."
  }
}

variable "domain_name" {
  description = "Public DNS name relayers use to reach the proxy, e.g. kms-connector-1.mpc.dev.zama.cloud. With route53_zone_id, it must sit in that zone; without it, point it at alb_dns_name (CNAME) in the DNS provider holding it."
  type        = string
}

variable "route53_zone_id" {
  description = "Optional ID of the public Route 53 hosted zone holding domain_name. When set, the module writes the ACM validation records and the ALB alias record there. When null, create the certificate_validation_records and a CNAME from domain_name to alb_dns_name in your own DNS: the apply waits until ACM sees the validation records."
  type        = string
  default     = null
}

variable "vpc_id" {
  description = "ID of the VPC that runs the EKS cluster hosting the proxy pods."
  type        = string
}

variable "subnet_ids" {
  description = "Public subnet IDs for the internet-facing ALB, in at least two availability zones."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "An ALB needs subnets in at least two availability zones."
  }
}

variable "allowed_ipv4_addresses" {
  description = "Optional set of source IPv4 addresses allowed to reach the ALB on TCP 443. Omit for public HTTPS access."
  type        = set(string)
  default     = null

  validation {
    condition = var.allowed_ipv4_addresses == null ? true : length(var.allowed_ipv4_addresses) > 0 && alltrue([
      for ip in var.allowed_ipv4_addresses : can(cidrnetmask("${ip}/32")) && try(cidrhost("${ip}/32", 0) == ip, false)
    ])
    error_message = "Provide at least one IPv4 address without a CIDR prefix, or omit allowed_ipv4_addresses for public HTTPS access."
  }
}

variable "namespace" {
  description = "Kubernetes namespace of the kms-connector proxy Service."
  type        = string
}

variable "service_name" {
  description = "Name of the kms-connector proxy Service rendered by the kms-connector chart (kmsConnectorProxy)."
  type        = string
}

variable "manage_namespace_readiness_gate_label" {
  description = "Set elbv2.k8s.aws/pod-readiness-gate-inject=enabled on the namespace so rollouts wait for the ALB to see new pods as healthy. When several exposures share a namespace, let only one of them manage the label: destroying any owner removes it. If another Terraform resource manages the namespace (e.g. mpc-party with create_namespace = true), set this to false and add the label there (namespace_labels), or its next apply removes it."
  type        = bool
  default     = true
}

variable "proxy_rate_limit_per_second" {
  description = "Per-signer limit configured on the proxy (KMS_CONNECTOR_RATE_LIMIT_PER_SECOND). Input of the WAF per-IP limit."
  type        = number
  default     = 100

  validation {
    condition     = var.proxy_rate_limit_per_second >= 1 && floor(var.proxy_rate_limit_per_second) == var.proxy_rate_limit_per_second
    error_message = "proxy_rate_limit_per_second must be a whole number of at least 1."
  }
}

variable "proxy_replicas" {
  description = "Number of proxy replicas (kmsConnectorProxy.replicas). Input of the WAF per-IP limit."
  type        = number
  default     = 1

  validation {
    condition     = var.proxy_replicas >= 1 && floor(var.proxy_replicas) == var.proxy_replicas
    error_message = "proxy_replicas must be a whole number of at least 1."
  }
}

variable "signers_per_ip" {
  description = "Number of relayer signers expected behind one source IP. Input of the WAF per-IP limit."
  type        = number
  default     = 1

  validation {
    condition     = var.signers_per_ip >= 1 && floor(var.signers_per_ip) == var.signers_per_ip
    error_message = "signers_per_ip must be a whole number of at least 1."
  }
}

variable "rate_limit_action" {
  description = "Action of the WAF per-IP rate rule: count (observe only) or block (answer 429 with Retry-After: 60)."
  type        = string
  default     = "block"

  validation {
    condition     = contains(["count", "block"], var.rate_limit_action)
    error_message = "rate_limit_action must be either 'count' or 'block'."
  }
}

variable "common_rule_set_action" {
  description = "Action of the AWS core rule set (AWSManagedRulesCommonRuleSet): block, or count to watch for false positives in the WAF logs before blocking."
  type        = string
  default     = "block"

  validation {
    condition     = contains(["count", "block"], var.common_rule_set_action)
    error_message = "common_rule_set_action must be either 'count' or 'block'."
  }
}

variable "enable_waf_metrics" {
  description = "Publish CloudWatch metrics for the web ACL and its rules. Alarms also enable these metrics. ALB metrics are automatic."
  type        = bool
  default     = false
}

variable "enable_access_logs" {
  description = "Send ALB access logs to log_destination."
  type        = bool
  default     = false
}

variable "enable_waf_logs" {
  description = "Send WAF request logs to log_destination with the Authorization header redacted."
  type        = bool
  default     = false
}

variable "log_destination" {
  description = "Destination for enabled logs: s3 (separate buckets) or cloudwatch (separate log groups, recommended for Grafana)."
  type        = string
  default     = "s3"

  validation {
    condition     = contains(["s3", "cloudwatch"], var.log_destination)
    error_message = "log_destination must be either 's3' or 'cloudwatch'."
  }
}

variable "log_retention_days" {
  description = "Retention in days for S3 objects or CloudWatch log events. For CloudWatch, use a supported retention period such as 14, 30 or 90."
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 1 && floor(var.log_retention_days) == var.log_retention_days
    error_message = "log_retention_days must be a whole number of at least 1."
  }
}

variable "force_destroy_log_buckets" {
  description = "Let terraform destroy delete the log buckets even when they still hold logs."
  type        = bool
  default     = false
}

variable "enable_alarms" {
  description = "Create CloudWatch alarms on WAF blocked requests, ALB 5xx answers and the healthy target count."
  type        = bool
  default     = false
}

variable "alarm_actions" {
  description = "ARNs notified when an alarm fires or recovers (e.g. SNS topics). Empty means the alarms only change state."
  type        = list(string)
  default     = []
}

variable "waf_blocked_requests_alarm_threshold" {
  description = "Requests blocked by the web ACL over 5 minutes above which the alarm fires."
  type        = number
  default     = 1000
}

variable "alb_5xx_alarm_threshold" {
  description = "5xx answers (from the ALB and from the proxy) over 5 minutes above which the alarm fires."
  type        = number
  default     = 10
}

variable "tags" {
  description = "Tags applied to every AWS resource created by the module."
  type        = map(string)
  default     = {}
}
