# kms-connector Proxy Exposure Module

Exposes the kms-connector proxy of an MPC party to relayers through an internet-facing AWS ALB protected by AWS WAF.

It wraps the [proxy-exposure](../proxy-exposure/) core, which holds the ALB, WAF, logging and alarm settings shared with the coprocessor-proxy exposure, and sets what belongs to the kms-connector proxy: the ALB re-encrypts to the pods on port 8443, health checks `/healthz` on port 9100, and the WAF lets through only `POST /v1/public-decrypt`, `/v1/user-decrypt`, `/v1/pad-decrypt` and `GET /version`.

The module creates the ACM certificate, the Route 53 records when `route53_zone_id` is set, the ALB with its HTTPS listener and target group, the web ACL, optional logging and alarms, and the `TargetGroupBinding` that lets the AWS Load Balancer Controller register the proxy pods.

Requirements on the cluster:

- AWS Load Balancer Controller v2 with the `TargetGroupBinding` CRD.
- The kms-connector chart deployed with `kmsConnectorProxy.enabled: true` and TLS enabled.

DNS without Route 53, restricting HTTPS access to known IPs, and monitoring work as described in the [core README](../proxy-exposure/README.md#dns). For Grafana, the [partner example](../../examples/kms-connector-proxy-exposure/terraform.tfvars.example) enables `enable_waf_metrics`, `enable_access_logs` and `enable_waf_logs` with `log_destination = "cloudwatch"` and `log_retention_days = 14`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.17 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.75 |
| <a name="requirement_kubernetes"></a> [kubernetes](#requirement\_kubernetes) | ~> 3.6 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_core"></a> [core](#module\_core) | ../proxy-exposure | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_alarm_actions"></a> [alarm\_actions](#input\_alarm\_actions) | ARNs notified when an alarm fires or recovers (e.g. SNS topics). Empty means the alarms only change state. | `list(string)` | `[]` | no |
| <a name="input_alb_5xx_alarm_threshold"></a> [alb\_5xx\_alarm\_threshold](#input\_alb\_5xx\_alarm\_threshold) | 5xx answers (from the ALB and from the proxy) over 5 minutes above which the alarm fires. | `number` | `10` | no |
| <a name="input_allowed_ipv4_addresses"></a> [allowed\_ipv4\_addresses](#input\_allowed\_ipv4\_addresses) | Optional set of source IPv4 addresses allowed to reach the ALB on TCP 443. Omit for public HTTPS access. | `set(string)` | `null` | no |
| <a name="input_common_rule_set_action"></a> [common\_rule\_set\_action](#input\_common\_rule\_set\_action) | Action of the AWS core rule set (AWSManagedRulesCommonRuleSet): block, or count to watch for false positives in the WAF logs before blocking. | `string` | `"block"` | no |
| <a name="input_domain_name"></a> [domain\_name](#input\_domain\_name) | Public DNS name relayers use to reach the proxy, e.g. kms-connector-1.mpc.dev.zama.cloud. With route53\_zone\_id, it must sit in that zone; without it, point it at alb\_dns\_name (CNAME) in the DNS provider holding it. | `string` | n/a | yes |
| <a name="input_enable_access_logs"></a> [enable\_access\_logs](#input\_enable\_access\_logs) | Send ALB access logs to log\_destination. | `bool` | `false` | no |
| <a name="input_enable_alarms"></a> [enable\_alarms](#input\_enable\_alarms) | Create CloudWatch alarms on WAF blocked requests, ALB 5xx answers and the healthy target count. | `bool` | `false` | no |
| <a name="input_enable_waf_logs"></a> [enable\_waf\_logs](#input\_enable\_waf\_logs) | Send WAF request logs to log\_destination with the Authorization header redacted. | `bool` | `false` | no |
| <a name="input_enable_waf_metrics"></a> [enable\_waf\_metrics](#input\_enable\_waf\_metrics) | Publish CloudWatch metrics for the web ACL and its rules. Alarms also enable these metrics. ALB metrics are automatic. | `bool` | `false` | no |
| <a name="input_force_destroy_log_buckets"></a> [force\_destroy\_log\_buckets](#input\_force\_destroy\_log\_buckets) | Let terraform destroy delete the log buckets even when they still hold logs. | `bool` | `false` | no |
| <a name="input_log_destination"></a> [log\_destination](#input\_log\_destination) | Destination for enabled logs: s3 (separate buckets) or cloudwatch (separate log groups, recommended for Grafana). | `string` | `"s3"` | no |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Retention in days for S3 objects or CloudWatch log events. For CloudWatch, use a supported retention period such as 14, 30 or 90. | `number` | `90` | no |
| <a name="input_manage_namespace_readiness_gate_label"></a> [manage\_namespace\_readiness\_gate\_label](#input\_manage\_namespace\_readiness\_gate\_label) | Set elbv2.k8s.aws/pod-readiness-gate-inject=enabled on the namespace so rollouts wait for the ALB to see new pods as healthy. When several exposures share a namespace, let only one of them manage the label: destroying any owner removes it. If another Terraform resource manages the namespace (e.g. mpc-party with create\_namespace = true), set this to false and add the label there (namespace\_labels), or its next apply removes it. | `bool` | `true` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the ALB, target group, web ACL, security group and TargetGroupBinding. Also used in the log bucket names, so it must be unique in the AWS account. | `string` | n/a | yes |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | Kubernetes namespace of the kms-connector proxy Service. | `string` | n/a | yes |
| <a name="input_proxy_rate_limit_per_second"></a> [proxy\_rate\_limit\_per\_second](#input\_proxy\_rate\_limit\_per\_second) | Per-signer limit configured on the proxy (KMS\_CONNECTOR\_RATE\_LIMIT\_PER\_SECOND). Input of the WAF per-IP limit. | `number` | `100` | no |
| <a name="input_proxy_replicas"></a> [proxy\_replicas](#input\_proxy\_replicas) | Number of proxy replicas (kmsConnectorProxy.replicas). Input of the WAF per-IP limit. | `number` | `1` | no |
| <a name="input_rate_limit_action"></a> [rate\_limit\_action](#input\_rate\_limit\_action) | Action of the WAF per-IP rate rule: count (observe only) or block (answer 429 with Retry-After: 60). | `string` | `"block"` | no |
| <a name="input_route53_zone_id"></a> [route53\_zone\_id](#input\_route53\_zone\_id) | Optional ID of the public Route 53 hosted zone holding domain\_name. When set, the module writes the ACM validation records and the ALB alias record there. When null, create the certificate\_validation\_records and a CNAME from domain\_name to alb\_dns\_name in your own DNS: the apply waits until ACM sees the validation records. | `string` | `null` | no |
| <a name="input_service_name"></a> [service\_name](#input\_service\_name) | Name of the kms-connector proxy Service rendered by the kms-connector chart (kmsConnectorProxy). | `string` | n/a | yes |
| <a name="input_signers_per_ip"></a> [signers\_per\_ip](#input\_signers\_per\_ip) | Number of relayer signers expected behind one source IP. Input of the WAF per-IP limit. | `number` | `1` | no |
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
| <a name="output_fqdn"></a> [fqdn](#output\_fqdn) | Public DNS name of the proxy. Relayers use https://<fqdn> as the kms-connector endpoint URL. |
| <a name="output_log_bucket_names"></a> [log\_bucket\_names](#output\_log\_bucket\_names) | Names of the log buckets created by the module, keyed by alb and waf. |
| <a name="output_security_group_id"></a> [security\_group\_id](#output\_security\_group\_id) | ID of the ALB security group. The TargetGroupBinding opens the proxy pods to it. |
| <a name="output_target_group_arn"></a> [target\_group\_arn](#output\_target\_group\_arn) | ARN of the target group the TargetGroupBinding registers the proxy pods in. |
| <a name="output_waf_rate_limit"></a> [waf\_rate\_limit](#output\_waf\_rate\_limit) | Requests per source IP over 60 seconds above which the WAF rate rule matches. |
| <a name="output_web_acl_arn"></a> [web\_acl\_arn](#output\_web\_acl\_arn) | ARN of the WAF web ACL associated with the ALB. |
<!-- END_TF_DOCS -->
