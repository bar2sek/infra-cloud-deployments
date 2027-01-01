# ==============================================================================
# Cloudflare DNS & Edge Redirects (Zero Public Homelab Ingress)
# ==============================================================================
# Legacy Cloudflare Tunnel (cloudflared), public tunnel CNAMEs, and Zero Trust
# Access applications were retired on 2027-01-01 after cutting personal remote
# access over to UDM-Pro native WireGuard VPN (vpn.bar2sek.com:51820).
#
# Cloudflare now handles only:
#   1. vpn.bar2sek.com (DNS-only A record updated by UDM-Pro DDNS)
#   2. aws.bar2sek.com (edge-only 302 redirect to AWS IAM Identity Center)
#   3. Email Routing rules (email-routing.tf)
#   4. Authoritative DNS zone for Let's Encrypt DNS-01 wildcard certs (Caddy)
# ==============================================================================

# 1. Dynamic DNS Record: vpn.bar2sek.com -> UDM-Pro WireGuard Endpoint
# DNS-only (grey cloud) because Cloudflare's HTTP proxy cannot carry WireGuard UDP.
# UDM-Pro's built-in Cloudflare DDNS updates the live WAN IP, so Terraform seeds
# an RFC 5737 placeholder and ignores subsequent `content` drift.
resource "cloudflare_record" "vpn_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "vpn"
  content = "192.0.2.1"
  type    = "A"
  ttl     = 300
  proxied = false

  lifecycle {
    ignore_changes = [content]
  }
}

# 2. Vanity Redirect: https://aws.bar2sek.com -> AWS IAM Identity Center Portal
# Uses an RFC 5737 dummy origin IP (192.0.2.1) with Cloudflare proxy enabled so
# the edge Redirect Rule intercepts every request before any origin connection.
resource "cloudflare_record" "aws_portal_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "aws"
  content = "192.0.2.1"
  type    = "A"
  proxied = true
}

resource "cloudflare_ruleset" "redirect_rules" {
  zone_id     = var.cloudflare_zone_id
  name        = "default"
  description = "Zone-level HTTP redirect rules"
  kind        = "zone"
  phase       = "http_request_dynamic_redirect"

  rules {
    action      = "redirect"
    description = "Redirect aws.${var.domain_name} to AWS IAM Identity Center portal"
    expression  = "(http.host eq \"aws.${var.domain_name}\")"
    enabled     = true

    action_parameters {
      from_value {
        status_code = 302
        target_url {
          value = var.aws_sso_portal_url
        }
        preserve_query_string = false
      }
    }
  }
}

