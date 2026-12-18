output "fqdn" {
  description = "Public DNS name of the proxy. Relayers use https://<fqdn> as the kms-connector endpoint URL."
  value       = var.route53_zone_id != null ? aws_route53_record.this[0].fqdn : var.domain_name
}

output "alb_arn" {
  description = "ARN of the ALB."
  value       = aws_lb.this.arn
}

output "alb_dns_name" {
  description = "AWS-generated DNS name of the ALB, the CNAME target of domain_name when route53_zone_id is null. Known once the web ACL protects the ALB."
  value       = aws_lb.this.dns_name

  depends_on = [aws_wafv2_web_acl_association.this]
}

output "certificate_validation_records" {
  description = "DNS records ACM checks to issue and renew the certificate, as name, type and value. Create them in your own DNS when route53_zone_id is null, and keep them: ACM renews the certificate only while they resolve."
  value = [
    for option in aws_acm_certificate.this.domain_validation_options : {
      name  = option.resource_record_name
      type  = option.resource_record_type
      value = option.resource_record_value
    }
  ]
}

output "target_group_arn" {
  description = "ARN of the target group the TargetGroupBinding registers the proxy pods in."
  value       = aws_lb_target_group.this.arn
}

output "web_acl_arn" {
  description = "ARN of the WAF web ACL associated with the ALB."
  value       = aws_wafv2_web_acl.this.arn
}

output "waf_rate_limit" {
  description = "Requests per source IP over 60 seconds above which the WAF rate rule matches."
  value       = local.waf_rate_limit
}

output "certificate_arn" {
  description = "ARN of the ACM certificate served by the HTTPS listener."
  value       = aws_acm_certificate.this.arn
}

output "security_group_id" {
  description = "ID of the ALB security group. The TargetGroupBinding opens the proxy pods to it."
  value       = aws_security_group.alb.id
}

output "log_bucket_names" {
  description = "Names of the log buckets created by the module, keyed by alb and waf."
  value       = { for key, bucket in aws_s3_bucket.logs : key => bucket.id }
}

output "cloudwatch_log_group_names" {
  description = "CloudWatch log group names for Logs Insights, keyed by alb and waf. Empty when no logs go to CloudWatch."
  value       = { for key, group in aws_cloudwatch_log_group.logs : key => group.name }
}
