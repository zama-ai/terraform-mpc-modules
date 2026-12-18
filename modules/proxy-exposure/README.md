# Proxy Exposure Module

Core shared by the proxy exposure modules. It puts an internet-facing AWS ALB protected by AWS WAF in front of a proxy running in EKS, and holds the security settings every exposure shares: TLS, WAF rules, per-IP rate limit, logs and alarms.

Call a wrapper rather than this module:

| Wrapper | Proxy | Clients | Repository |
| ------- | ----- | ------- | ---------- |
| [kms-connector-proxy-exposure](../kms-connector-proxy-exposure/) | kms-connector proxy of an MPC party | relayers | this repository |
| `coprocessor-proxy-exposure` | coprocessor-proxy of a coprocessor | KMS operators | [terraform-coprocessor-modules](https://github.com/zama-ai/terraform-coprocessor-modules) |

The module creates the ACM certificate, the Route 53 records when `route53_zone_id` is set, the ALB with its HTTPS listener and target group, the web ACL, optional logging and alarms, and the `TargetGroupBinding` that lets the AWS Load Balancer Controller register the proxy pods. The proxy keeps its own TLS: the ALB re-encrypts to the pods on `proxy_port` and health checks `health_check_path` on `health_check_port`.

Requirements on the cluster:

- AWS Load Balancer Controller v2 with the `TargetGroupBinding` CRD.
- A proxy Service whose ports carry the same numbers as the container ports.

## Writing a wrapper

A wrapper passes its callers' inputs through and sets what belongs to its proxy:

- `proxy_port`, `health_check_port` and `health_check_path`, from the proxy's chart.
- `idle_timeout`: above the longest answer and the clients' idle close, below the proxy's keep-alive.
- `deregistration_delay`: the proxy's shutdown delay plus its longest answer.
- `allowed_routes`: the proxy's routes, at least two entries. Every other request gets a 403 with `{"code":"unknown","message":"blocked by the WAF: route not allowed","retryable":false}`, a code both the kms-connector and coprocessor APIs already use.
- `rate_limited_error_code`: the proxy API's own code for a 429.
- `common_rule_set_rules_to_count`: rules of the AWS core rule set that legitimate clients would trip.
- A default for `proxy_rate_limit_per_second` equal to the proxy's per-signer limit.
- `proxy_description` and `client_description`, used in resource descriptions.

In this repository, source the core with `source = "../proxy-exposure"`. From another repository, pin it: `source = "git::https://github.com/zama-ai/terraform-mpc-modules.git//modules/proxy-exposure?ref=<tag>"`.

## DNS

With `route53_zone_id`, the module writes the ACM validation records and an alias record from `domain_name` to the ALB in that Route 53 zone.

Without it, `domain_name` can sit in any DNS provider. Create there:

- the records listed in `certificate_validation_records`. Keep them: ACM renews the certificate only while they resolve.
- a CNAME from `domain_name` to `alb_dns_name`. A CNAME cannot sit at a zone apex, so use a subdomain.

The apply waits until ACM sees the validation records, so create them in the same apply (for example with your DNS provider's Terraform resources reading `certificate_validation_records`) or while it waits. If the domain has CAA records, they must allow `amazon.com`. A new ALB gets a new DNS name: update the CNAME if the ALB is replaced.

## Restricting HTTPS access

Omit `allowed_ipv4_addresses` for public HTTPS access. To restrict access to known NAT egress IPs, set `allowed_ipv4_addresses = ["192.0.2.10", "192.0.2.11"]`. The ALB security group then allows TCP 443 only from those individual addresses. An empty set is invalid.

The restriction applies to every client sharing those egress IPs. WAF and proxy authentication still apply.

## Monitoring

The ALB publishes CloudWatch metrics automatically. WAF metrics and both log streams are opt-in. Enabling alarms also enables WAF metrics. Use `cloudwatch_log_group_names` to find the two log groups for Logs Insights. WAF masks the `Authorization` header in logs and sampled requests.

CloudWatch delivery requires permissions to manage log groups, log deliveries and log resource policies, including `elasticloadbalancing:AllowVendedLogDeliveryForResource` for ALB access logs. To use S3 instead, keep `log_destination = "s3"` (the default). Each enabled stream gets its own bucket.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.11 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.0 |
| <a name="requirement_kubernetes"></a> [kubernetes](#requirement\_kubernetes) | >= 2.23, < 4.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | ~> 6.0 |
| <a name="provider_kubernetes"></a> [kubernetes](#provider\_kubernetes) | >= 2.23, < 4.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_acm_certificate.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate) | resource |
| [aws_acm_certificate_validation.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate_validation) | resource |
| [aws_cloudwatch_log_delivery.alb](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery) | resource |
| [aws_cloudwatch_log_delivery_destination.alb](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery_destination) | resource |
| [aws_cloudwatch_log_delivery_source.alb](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery_source) | resource |
| [aws_cloudwatch_log_group.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_metric_alarm.alb_5xx](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.no_healthy_target](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.waf_blocked_requests](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_lb.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb) | resource |
| [aws_lb_listener.https](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_listener) | resource |
| [aws_lb_target_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_target_group) | resource |
| [aws_route53_record.certificate_validation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_s3_bucket.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_policy.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_security_group.alb](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_vpc_security_group_egress_rule.alb_to_proxy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.alb_https](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_wafv2_web_acl.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/wafv2_web_acl) | resource |
| [aws_wafv2_web_acl_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/wafv2_web_acl_association) | resource |
| [aws_wafv2_web_acl_logging_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/wafv2_web_acl_logging_configuration) | resource |
| [kubernetes_labels.readiness_gate](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/labels) | resource |
| [kubernetes_manifest.target_group_binding](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/manifest) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy_document.alb_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.waf_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_alarm_actions"></a> [alarm\_actions](#input\_alarm\_actions) | ARNs notified when an alarm fires or recovers (e.g. SNS topics). Empty means the alarms only change state. | `list(string)` | `[]` | no |
| <a name="input_alb_5xx_alarm_threshold"></a> [alb\_5xx\_alarm\_threshold](#input\_alb\_5xx\_alarm\_threshold) | 5xx answers (from the ALB and from the proxy) over 5 minutes above which the alarm fires. | `number` | `10` | no |
| <a name="input_allowed_ipv4_addresses"></a> [allowed\_ipv4\_addresses](#input\_allowed\_ipv4\_addresses) | Optional set of source IPv4 addresses allowed to reach the ALB on TCP 443. Omit for public HTTPS access. | `set(string)` | `null` | no |
| <a name="input_allowed_routes"></a> [allowed\_routes](#input\_allowed\_routes) | Requests the WAF lets through, one entry per method: path matches the URI path exactly, path\_regex as a regex; set exactly one. Every other request gets a 403 in the proxy's error shape. | <pre>list(object({<br/>    method     = string<br/>    path       = optional(string)<br/>    path_regex = optional(string)<br/>  }))</pre> | n/a | yes |
| <a name="input_client_description"></a> [client\_description](#input\_client\_description) | Who calls the proxy, e.g. relayers. Used in the description of the ALB ingress rule. | `string` | n/a | yes |
| <a name="input_common_rule_set_action"></a> [common\_rule\_set\_action](#input\_common\_rule\_set\_action) | Action of the AWS core rule set (AWSManagedRulesCommonRuleSet): block, or count to watch for false positives in the WAF logs before blocking. | `string` | `"block"` | no |
| <a name="input_common_rule_set_rules_to_count"></a> [common\_rule\_set\_rules\_to\_count](#input\_common\_rule\_set\_rules\_to\_count) | Rules of AWSManagedRulesCommonRuleSet set to count instead of block, for legitimate traffic they would stop (e.g. SizeRestrictions\_BODY for bodies over 8 KB, NoUserAgent\_HEADER for clients without a User-Agent). | `list(string)` | n/a | yes |
| <a name="input_deregistration_delay"></a> [deregistration\_delay](#input\_deregistration\_delay) | Seconds the ALB lets in-flight requests finish on a pod leaving the target group: the proxy's shutdown delay plus its longest answer. | `number` | n/a | yes |
| <a name="input_domain_name"></a> [domain\_name](#input\_domain\_name) | Public DNS name clients use to reach the proxy, e.g. kms-connector-1.mpc.dev.zama.cloud. With route53\_zone\_id, it must sit in that zone; without it, point it at alb\_dns\_name (CNAME) in the DNS provider holding it. | `string` | n/a | yes |
| <a name="input_enable_access_logs"></a> [enable\_access\_logs](#input\_enable\_access\_logs) | Send ALB access logs to log\_destination. | `bool` | `false` | no |
| <a name="input_enable_alarms"></a> [enable\_alarms](#input\_enable\_alarms) | Create CloudWatch alarms on WAF blocked requests, ALB 5xx answers and the healthy target count. | `bool` | `false` | no |
| <a name="input_enable_waf_logs"></a> [enable\_waf\_logs](#input\_enable\_waf\_logs) | Send WAF request logs to log\_destination with the Authorization header redacted. | `bool` | `false` | no |
| <a name="input_enable_waf_metrics"></a> [enable\_waf\_metrics](#input\_enable\_waf\_metrics) | Publish CloudWatch metrics for the web ACL and its rules. Alarms also enable these metrics. ALB metrics are automatic. | `bool` | `false` | no |
| <a name="input_force_destroy_log_buckets"></a> [force\_destroy\_log\_buckets](#input\_force\_destroy\_log\_buckets) | Let terraform destroy delete the log buckets even when they still hold logs. | `bool` | `false` | no |
| <a name="input_health_check_path"></a> [health\_check\_path](#input\_health\_check\_path) | Path the ALB checks on health\_check\_port. A 200 answer marks the pod healthy. | `string` | n/a | yes |
| <a name="input_health_check_port"></a> [health\_check\_port](#input\_health\_check\_port) | Container port serving health\_check\_path over plain HTTP. | `number` | n/a | yes |
| <a name="input_idle_timeout"></a> [idle\_timeout](#input\_idle\_timeout) | ALB idle timeout in seconds. Keep it above the longest answer and the clients' idle close, and below the proxy's keep-alive. | `number` | n/a | yes |
| <a name="input_log_destination"></a> [log\_destination](#input\_log\_destination) | Destination for enabled logs: s3 (separate buckets) or cloudwatch (separate log groups, recommended for Grafana). | `string` | `"s3"` | no |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Retention in days for S3 objects or CloudWatch log events. For CloudWatch, use a supported retention period such as 14, 30 or 90. | `number` | `90` | no |
| <a name="input_manage_namespace_readiness_gate_label"></a> [manage\_namespace\_readiness\_gate\_label](#input\_manage\_namespace\_readiness\_gate\_label) | Set elbv2.k8s.aws/pod-readiness-gate-inject=enabled on the namespace so rollouts wait for the ALB to see new pods as healthy. When several exposures share a namespace, let only one of them manage the label: destroying any owner removes it. If another Terraform resource manages the namespace (e.g. mpc-party with create\_namespace = true), set this to false and add the label there (namespace\_labels), or its next apply removes it. | `bool` | `true` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the ALB, target group, web ACL, security group and TargetGroupBinding. Also used in the log bucket names, so it must be unique in the AWS account. | `string` | n/a | yes |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | Kubernetes namespace of the proxy Service. | `string` | n/a | yes |
| <a name="input_proxy_description"></a> [proxy\_description](#input\_proxy\_description) | What the ALB fronts, e.g. kms-connector proxy. Used in the descriptions of the security group, its rules, the web ACL and the alarms. | `string` | n/a | yes |
| <a name="input_proxy_port"></a> [proxy\_port](#input\_proxy\_port) | Container port of the proxy's HTTPS listener. The ALB re-encrypts to it. | `number` | n/a | yes |
| <a name="input_proxy_rate_limit_per_second"></a> [proxy\_rate\_limit\_per\_second](#input\_proxy\_rate\_limit\_per\_second) | Per-signer limit configured on the proxy, in requests per second per replica. Input of the WAF per-IP limit. | `number` | `100` | no |
| <a name="input_proxy_replicas"></a> [proxy\_replicas](#input\_proxy\_replicas) | Number of proxy replicas. Input of the WAF per-IP limit. | `number` | `1` | no |
| <a name="input_rate_limit_action"></a> [rate\_limit\_action](#input\_rate\_limit\_action) | Action of the WAF per-IP rate rule: count (observe only) or block (answer 429 with Retry-After: 60). | `string` | `"block"` | no |
| <a name="input_rate_limited_error_code"></a> [rate\_limited\_error\_code](#input\_rate\_limited\_error\_code) | Error code of the WAF's 429 answer. Use a code of the proxy's own API so clients read it like the proxy's own refusals. | `string` | n/a | yes |
| <a name="input_route53_zone_id"></a> [route53\_zone\_id](#input\_route53\_zone\_id) | Optional ID of the public Route 53 hosted zone holding domain\_name. When set, the module writes the ACM validation records and the ALB alias record there. When null, create the certificate\_validation\_records and a CNAME from domain\_name to alb\_dns\_name in your own DNS: the apply waits until ACM sees the validation records. | `string` | `null` | no |
| <a name="input_service_name"></a> [service\_name](#input\_service\_name) | Name of the proxy Service. Its ports must carry the same numbers as proxy\_port and health\_check\_port. | `string` | n/a | yes |
| <a name="input_signers_per_ip"></a> [signers\_per\_ip](#input\_signers\_per\_ip) | Number of client signers expected behind one source IP. Input of the WAF per-IP limit. | `number` | `1` | no |
| <a name="input_subnet_ids"></a> [subnet\_ids](#input\_subnet\_ids) | Public subnet IDs for the internet-facing ALB, in at least two availability zones. | `list(string)` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to every AWS resource created by the module. | `map(string)` | `{}` | no |
| <a name="input_vpc_id"></a> [vpc\_id](#input\_vpc\_id) | ID of the VPC that runs the EKS cluster hosting the proxy pods. | `string` | n/a | yes |
| <a name="input_waf_blocked_requests_alarm_threshold"></a> [waf\_blocked\_requests\_alarm\_threshold](#input\_waf\_blocked\_requests\_alarm\_threshold) | Requests blocked by the web ACL over 5 minutes above which the alarm fires. | `number` | `1000` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_alb_arn"></a> [alb\_arn](#output\_alb\_arn) | ARN of the ALB. |
| <a name="output_alb_dns_name"></a> [alb\_dns\_name](#output\_alb\_dns\_name) | AWS-generated DNS name of the ALB, the CNAME target of domain\_name when route53\_zone\_id is null. Known once the web ACL protects the ALB. |
| <a name="output_certificate_arn"></a> [certificate\_arn](#output\_certificate\_arn) | ARN of the ACM certificate served by the HTTPS listener. |
| <a name="output_certificate_validation_records"></a> [certificate\_validation\_records](#output\_certificate\_validation\_records) | DNS records ACM checks to issue and renew the certificate, as name, type and value. Create them in your own DNS when route53\_zone\_id is null, and keep them: ACM renews the certificate only while they resolve. |
| <a name="output_cloudwatch_log_group_names"></a> [cloudwatch\_log\_group\_names](#output\_cloudwatch\_log\_group\_names) | CloudWatch log group names for Logs Insights, keyed by alb and waf. Empty when no logs go to CloudWatch. |
| <a name="output_fqdn"></a> [fqdn](#output\_fqdn) | Public DNS name of the proxy. Clients reach it at https://<fqdn>. |
| <a name="output_log_bucket_names"></a> [log\_bucket\_names](#output\_log\_bucket\_names) | Names of the log buckets created by the module, keyed by alb and waf. |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | ID of the ALB security group. The TargetGroupBinding opens the proxy pods to it. |
| <a name="output_target_group_arn"></a> [target\_group\_arn](#output\_target\_group\_arn) | ARN of the target group the TargetGroupBinding registers the proxy pods in. |
| <a name="output_waf_rate_limit"></a> [waf\_rate\_limit](#output\_waf\_rate\_limit) | Requests per source IP over 60 seconds above which the WAF rate rule matches. |
| <a name="output_web_acl_arn"></a> [web\_acl\_arn](#output\_web\_acl\_arn) | ARN of the WAF web ACL associated with the ALB. |
<!-- END_TF_DOCS -->
