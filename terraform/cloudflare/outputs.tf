output "vpn_hostname" {
  value       = cloudflare_record.vpn_dns.hostname
  description = "Public DNS-only hostname updated by UDM-Pro DDNS for WireGuard VPN"
}

output "aws_portal_hostname" {
  value       = cloudflare_record.aws_portal_dns.hostname
  description = "Vanity redirect hostname for AWS IAM Identity Center portal"
}
