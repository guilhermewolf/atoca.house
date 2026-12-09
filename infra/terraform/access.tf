
resource "cloudflare_zero_trust_access_service_token" "kf_events" {
  account_id = var.account_id
  name       = "kf-events-worker"
  duration   = "forever"
}

resource "cloudflare_zero_trust_access_application" "n8n_webhooks" {
  account_id = var.account_id
  name       = "n8n webhooks (hooks.atoca.house)"
  type       = "self_hosted"
  domain     = "hooks.atoca.house"

  destinations = [{
    type = "public"
    uri  = "hooks.atoca.house"
  }]

  app_launcher_visible      = false
  auto_redirect_to_identity = false

  policies = [{
    name       = "kf-events worker only"
    decision   = "non_identity"
    precedence = 1
    include = [{
      service_token = {
        token_id = cloudflare_zero_trust_access_service_token.kf_events.id
      }
    }]
  }]
}

# Kaneo GitHub App webhook. GitHub can't present the service token above, so
# this one path (more specific than the host-wide app, so it wins) bypasses
# Access for GitHub's webhook source ranges only. Kaneo verifies every
# delivery's HMAC signature with GITHUB_WEBHOOK_SECRET.
# ponytail: ranges copied from `gh api meta --jq .hooks` (2026-12-09); refresh
# if GitHub deliveries start failing with a Cloudflare Access 403.
locals {
  github_hook_cidrs = [
    "9.234.106.48/28", "9.234.98.160/28", "9.234.98.176/28",
    "192.30.252.0/22", "185.199.108.0/22", "140.82.112.0/20", "143.55.64.0/20",
    "2a0a:a440::/29", "2606:50c0::/32",
  ]
}

resource "cloudflare_zero_trust_access_application" "kaneo_github_webhook" {
  account_id = var.account_id
  name       = "Kaneo GitHub webhook (hooks.atoca.house)"
  type       = "self_hosted"
  domain     = "hooks.atoca.house/api/github-integration/webhook"

  destinations = [{
    type = "public"
    uri  = "hooks.atoca.house/api/github-integration/webhook"
  }]

  app_launcher_visible      = false
  auto_redirect_to_identity = false

  policies = [{
    name       = "GitHub webhook sources"
    decision   = "bypass"
    precedence = 1
    include    = [for cidr in local.github_hook_cidrs : { ip = { ip = cidr } }]
  }]
}
