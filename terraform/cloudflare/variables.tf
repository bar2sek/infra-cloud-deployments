variable "domain_name" {
  type        = string
  description = "Primary domain name"
  default     = "bar2sek.com"
}

variable "destination_email" {
  type        = string
  description = "Destination inbox email address for Email Routing forwarding (override in private terraform.tfvars)"
  default     = "user@example.com"
}

variable "cloudflare_api_token" {
  type        = string
  description = "Cloudflare API Token"
  sensitive   = true
}

variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare Account ID"
}

variable "cloudflare_zone_id" {
  type        = string
  description = "Cloudflare DNS Zone ID"
}

variable "aws_sso_portal_url" {
  type        = string
  description = "AWS IAM Identity Center access portal URL redirected from aws.<domain_name>"
  default     = "https://ssoins-72236b1748a45a03.portal.us-east-1.app.aws"
}
