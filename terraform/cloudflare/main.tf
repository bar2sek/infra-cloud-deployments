# Random secret for Cloudflare Tunnel encryption
resource "random_id" "tunnel_secret" {
  byte_length = 35
}

# 1. Cloudflare Tunnel Creation
resource "cloudflare_zero_trust_tunnel_cloudflared" "homelab_tunnel" {
  account_id = var.cloudflare_account_id
  name       = local.tunnel_name
  secret     = random_id.tunnel_secret.b64_std
}

# 2. Cloudflare Tunnel Ingress Configuration
resource "cloudflare_zero_trust_tunnel_cloudflared_config" "homelab_tunnel_config" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id

  config {
    ingress_rule {
      hostname = "tesla.${var.domain_name}"
      service  = "http://teslamate.teslamate.svc.cluster.local:4000"
    }
    ingress_rule {
      hostname = "finance.${var.domain_name}"
      service  = "http://actual-budget-service.finance.svc.cluster.local:80"
    }
    ingress_rule {
      hostname = "diet.${var.domain_name}"
      service  = "http://mealie-service.mealie.svc.cluster.local:80"
    }
    ingress_rule {
      hostname = "grafana.${var.domain_name}"
      service  = "https://ingress-nginx-controller.ingress-nginx.svc.cluster.local:443"
      origin_request {
        no_tls_verify = true
      }
    }
    ingress_rule {
      hostname = "omni.${var.domain_name}"
      service  = "https://10.10.10.5:443"
      origin_request {
        no_tls_verify = true
      }
    }
    ingress_rule {
      hostname = "nas.${var.domain_name}"
      service  = "https://10.0.1.223:5001" # Synology DSM (self-signed cert)
      origin_request {
        no_tls_verify = true
      }
    }
    ingress_rule {
      hostname = "ceph.${var.domain_name}"
      service  = "https://ingress-nginx-controller.ingress-nginx.svc.cluster.local:443"
      origin_request {
        no_tls_verify = true
      }
    }
    ingress_rule {
      hostname = "auth.${var.domain_name}"
      service  = "https://ingress-nginx-controller.ingress-nginx.svc.cluster.local:443"
      origin_request {
        no_tls_verify = true
      }
    }
    # Catch-all rule
    ingress_rule {
      service = "http_status:404"
    }

  }
}

# 3. CNAME DNS Records Pointing Subdomains to Tunnel
resource "cloudflare_record" "tesla_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "tesla"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "finance_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "finance"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "diet_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "diet"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "grafana_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "grafana"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "omni_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "omni"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "nas_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "nas"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "ceph_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "ceph"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}

resource "cloudflare_record" "auth_dns" {
  zone_id = var.cloudflare_zone_id
  name    = "auth"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.homelab_tunnel.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
}


# 4. Cloudflare Zero Trust Access Applications (SSO Protection)
moved {
  from = cloudflare_zero_trust_access_application.admin_apps
  to   = cloudflare_zero_trust_access_application.apps["grafana"]
}

moved {
  from = cloudflare_zero_trust_access_policy.admin_apps_policy
  to   = cloudflare_zero_trust_access_policy.apps_policy["grafana"]
}

resource "cloudflare_zero_trust_access_application" "apps" {
  for_each         = local.access_apps
  zone_id          = var.cloudflare_zone_id
  name             = each.value.name
  domain           = "${each.value.subdomain}.${var.domain_name}"
  type             = "self_hosted"
  session_duration = each.value.session_duration

  # Offer only Entra ID: an empty list means "every account login method",
  # which includes the email one-time PIN (inbox access alone, no MFA).
  allowed_idps              = [local.access_idp_entra_id]
  auto_redirect_to_identity = false
}

resource "cloudflare_zero_trust_access_policy" "apps_policy" {
  for_each       = local.access_apps
  application_id = cloudflare_zero_trust_access_application.apps[each.key].id
  zone_id        = var.cloudflare_zone_id
  name           = "Allow Authorized Homelab Admin"
  precedence     = "1"
  decision       = "allow"

  include {
    email = [var.destination_email]
  }

  # Entra must report MFA in the token's `amr` claim (RFC 8176). A sign-in
  # without MFA is rejected, even when Entra itself accepted it.
  # No `login_method` rule: the API accepts it but silently drops it (cause
  # unconfirmed), which leaves a permanent plan diff. `allowed_idps` above
  # already limits sign-in to Entra ID.
  require {
    auth_method = "mfa"
  }
}

# Path-scoped bypass for Authentik's OIDC back-channel (see locals.tf).
resource "cloudflare_zero_trust_access_application" "authentik_backchannel" {
  for_each         = local.authentik_backchannel_paths
  zone_id          = var.cloudflare_zone_id
  name             = each.value
  domain           = "auth.${var.domain_name}/${each.key}"
  type             = "self_hosted"
  session_duration = "24h"
}

resource "cloudflare_zero_trust_access_policy" "authentik_backchannel_bypass" {
  for_each       = local.authentik_backchannel_paths
  application_id = cloudflare_zero_trust_access_application.authentik_backchannel[each.key].id
  zone_id        = var.cloudflare_zone_id
  name           = "Bypass: OIDC back-channel (client-authenticated)"
  precedence     = "1"
  decision       = "bypass"

  include {
    everyone = true
  }
}

# 5. Microsoft Entra ID (Azure AD) Identity Provider
# Configured via Zero Trust Integrations (Id: c85875c7-a031-4b14-8b75-b61ecb8f2dbd)
# Cloudflare API policy restricts automated User API tokens from mutating
# tenant-level authentication IdPs (1010 auth.forbidden).

# 6. Dynamic DNS Record: vpn.bar2sek.com -> UDM-Pro WireGuard Endpoint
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

# 7. Vanity Redirect: https://aws.bar2sek.com -> AWS IAM Identity Center Portal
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

