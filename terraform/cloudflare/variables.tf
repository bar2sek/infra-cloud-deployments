variable "platform" {
  type        = string
  description = "Abbreviated platform identifier"
  default     = "clf"
}

variable "env" {
  type        = string
  description = "Deployment environment"
  default     = "prod"
}

variable "region_code" {
  type        = string
  description = "Shortened Region Code for Ohio"
  default     = "use2"
}

variable "iteration" {
  type        = string
  description = "Three character iteration sequence"
  default     = "001"
}

variable "domain_name" {
  type        = string
  description = "Primary domain name"
  default     = "bar2sek.com"
}

variable "destination_email" {
  type        = string
  description = "Destination inbox email address for forwarding (override in private terraform.tfvars)"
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

variable "entra_client_id" {
  type        = string
  description = "Microsoft Entra ID Application (Client) ID"
  default     = ""
}

variable "entra_client_secret" {
  type        = string
  description = "Microsoft Entra ID Application Client Secret"
  sensitive   = true
  default     = ""
}

variable "entra_tenant_id" {
  type        = string
  description = "Microsoft Entra ID Directory (Tenant) ID"
  default     = ""
}

variable "aws_sso_portal_url" {
  type        = string
  description = "AWS IAM Identity Center access portal URL redirected from aws.<domain_name>"
  default     = "https://ssoins-72236b1748a45a03.portal.us-east-1.app.aws"
}
