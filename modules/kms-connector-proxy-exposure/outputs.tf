output "fqdn" {
  description = "Public DNS name of the proxy. Relayers use https://<fqdn> as the kms-connector endpoint URL."
  value       = module.core.fqdn
}

output "alb_arn" {
  description = "ARN of the ALB."
  value       = module.core.alb_arn
}

output "alb_dns_name" {
  description = "AWS-generated DNS name of the ALB, the CNAME target of domain_name when route53_zone_id is null. Known once the web ACL protects the ALB."
  value       = module.core.alb_dns_name
}

output "certificate_validation_records" {
  description = "DNS records ACM checks to issue and renew the certificate, as name, type and value. Create them in your own DNS when route53_zone_id is null, and keep them: ACM renews the certificate only while they resolve."
  value       = module.core.certificate_validation_records
}

output "target_group_arn" {
  description = "ARN of the target group the TargetGroupBinding registers the proxy pods in."
  value       = module.core.target_group_arn
}

output "web_acl_arn" {
  description = "ARN of the WAF web ACL associated with the ALB."
  value       = module.core.web_acl_arn
}

output "waf_rate_limit" {
  description = "Requests per source IP over 60 seconds above which the WAF rate rule matches."
  value       = module.core.waf_rate_limit
}

output "certificate_arn" {
  description = "ARN of the ACM certificate served by the HTTPS listener."
  value       = module.core.certificate_arn
}

output "security_group_id" {
  description = "ID of the ALB security group. The TargetGroupBinding opens the proxy pods to it."
  value       = module.core.security_group_id
}

output "log_bucket_names" {
  description = "Names of the log buckets created by the module, keyed by alb and waf."
  value       = module.core.log_bucket_names
}

output "cloudwatch_log_group_names" {
  description = "CloudWatch log group names for Logs Insights, keyed by alb and waf. Empty when no logs go to CloudWatch."
  value       = module.core.cloudwatch_log_group_names
}
