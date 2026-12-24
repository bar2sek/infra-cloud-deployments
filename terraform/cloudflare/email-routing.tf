# ==============================================================================
# 7. Cloudflare Email Routing Rules (AWS Account Root Aliases)
# ==============================================================================
# Forwards per-account AWS root addresses (<alias>@bar2sek.com) into the
# verified personal inbox (var.destination_email, set via gitignored tfvars /
# GitHub secret). Adding a new AWS member account email is a one-line addition
# to `aws_email_routing_aliases`.
# ==============================================================================

locals {
  aws_email_routing_aliases = toset([
    "aws-homelab-prod",
  ])
}

resource "cloudflare_email_routing_rule" "aws_accounts" {
  for_each = local.aws_email_routing_aliases

  zone_id = var.cloudflare_zone_id
  name    = "Forward ${each.value}@${var.domain_name}"
  enabled = true

  matcher {
    type  = "literal"
    field = "to"
    value = "${each.value}@${var.domain_name}"
  }

  action {
    type  = "forward"
    value = [var.destination_email]
  }
}
