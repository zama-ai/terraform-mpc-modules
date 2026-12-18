# AWS Configuration
variable "aws_region" {
  description = "AWS region where resources will be created"
  type        = string
  default     = "eu-west-1"
}

variable "aws_profile" {
  description = "AWS profile to use for authentication"
  type        = string
  default     = "default"
}

# Kubernetes Provider Configuration
variable "kubeconfig_path" {
  description = "Path to the kubeconfig file"
  type        = string
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  description = "Kubernetes context to use from the kubeconfig file"
  type        = string
  default     = ""
}

variable "cluster_name" {
  description = "Name of the EKS cluster running the kms-connector proxy"
  type        = string
}

variable "use_eks_cluster_authentication" {
  description = "Whether to use EKS cluster authentication"
  type        = bool
  default     = false
}

# Exposure Configuration
variable "name" {
  description = "Name of the exposure (ALB, target group, web ACL)"
  type        = string
}

variable "domain_name" {
  description = "Public DNS name of the proxy"
  type        = string
}

variable "route53_zone_id" {
  description = "ID of the public Route 53 hosted zone holding domain_name"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC running the EKS cluster"
  type        = string
}

variable "subnet_ids" {
  description = "Public subnet IDs for the ALB"
  type        = list(string)
}

variable "allowed_ipv4_addresses" {
  description = "Restrict ALB HTTPS to these source IPv4 addresses. Omit for public access."
  type        = set(string)
  default     = null
}

variable "namespace" {
  description = "Kubernetes namespace of the kms-connector proxy Service"
  type        = string
  default     = "kms"
}

variable "service_name" {
  description = "Name of the kms-connector proxy Service"
  type        = string
}

variable "proxy_rate_limit_per_second" {
  description = "Per-signer limit configured on the proxy (KMS_CONNECTOR_RATE_LIMIT_PER_SECOND)"
  type        = number
  default     = 100
}

variable "rate_limit_action" {
  description = "Action of the WAF per-IP rate rule: count or block"
  type        = string
  default     = "block"
}

variable "enable_waf_metrics" {
  description = "Publish web ACL and rule metrics to CloudWatch"
  type        = bool
  default     = false
}

variable "enable_access_logs" {
  description = "Enable ALB access logs"
  type        = bool
  default     = false
}

variable "enable_waf_logs" {
  description = "Enable WAF request logs"
  type        = bool
  default     = false
}

variable "log_destination" {
  description = "Destination for enabled logs: s3 or cloudwatch"
  type        = string
  default     = "s3"
}

variable "log_retention_days" {
  description = "Number of days to retain logs"
  type        = number
  default     = 90
}

# Tagging
variable "common_tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}
