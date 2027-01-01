# Baseline security response headers for every proxied hostname.
# Each header is only added when the origin did not already send it,
# so apps with stricter values (e.g. Authelia) keep their own.
resource "cloudflare_ruleset" "security_headers" {
  zone_id     = var.zone_id
  name        = "Security headers"
  description = "Baseline security headers when the origin omits them"
  kind        = "zone"
  phase       = "http_response_headers_transform"

  rules = [
    {
      description = "X-Content-Type-Options"
      expression  = "not any(lower(http.response.headers.names[*])[*] == \"x-content-type-options\")"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "X-Content-Type-Options" = { operation = "set", value = "nosniff" }
        }
      }
    },
    {
      description = "X-Frame-Options"
      expression  = "not any(lower(http.response.headers.names[*])[*] == \"x-frame-options\")"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "X-Frame-Options" = { operation = "set", value = "SAMEORIGIN" }
        }
      }
    },
    {
      description = "Referrer-Policy"
      expression  = "not any(lower(http.response.headers.names[*])[*] == \"referrer-policy\")"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "Referrer-Policy" = { operation = "set", value = "strict-origin-when-cross-origin" }
        }
      }
    },
    {
      description = "Permissions-Policy"
      expression  = "not any(lower(http.response.headers.names[*])[*] == \"permissions-policy\")"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "Permissions-Policy" = { operation = "set", value = "camera=(), microphone=(), geolocation=(), payment=(), usb=()" }
        }
      }
    },
    {
      description = "Strip framework fingerprint"
      expression  = "true"
      action      = "rewrite"
      action_parameters = {
        headers = {
          "X-Powered-By" = { operation = "remove" }
        }
      }
    },
  ]
}

# Zone custom-rules entrypoint (one per zone). Anything not listed here is
# deleted on apply. The free plan allows 5 rules; 3 are used, so 2 are free for
# an emergency block. Skip rules can't exempt anything from Bot Fight Mode.
locals {
  # Decoded repeatedly and lowercased: /.ENV and /%252f%252eenv got past the
  # old case-sensitive matches.
  waf_path  = "lower(url_decode(http.request.uri.path, \"r\"))"
  waf_query = "lower(url_decode(http.request.uri.query, \"r\"))"
  # http.host keeps a port sent by the client, so match the start of it.
  waf_host = "lower(http.host)"

  waf_probe_path_parts = ["/wp-", "phpmyadmin", "phpinfo", "xmlrpc", "/cgi-bin/", "/actuator"]
  waf_probe_path_ends  = [".php", ".asp", ".aspx", ".jsp", ".cgi", ".sql", ".bak"]
  waf_probe_queries    = ["union select", "<script", "javascript:", "' or '1'='1", "$${jndi:", "/etc/passwd"]
}

resource "cloudflare_ruleset" "waf_custom" {
  zone_id = var.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = [
    # Browsers never brotli-encode request bodies; the content-encoding clause
    # closes the inbound path to the Node.js Brotli decoder RCE (CVE-2026-111497).
    {
      ref         = "5bae6253cede4e9c9119f8637113ad54"
      description = "Block Common Attacks"
      expression = join(" or ", concat(
        ["(not cf.edge.server_port in {80 443})"],
        ["(${local.waf_path} contains \"/.\" and not ${local.waf_path} contains \"/.well-known/\")"],
        [for s in local.waf_probe_path_parts : "(${local.waf_path} contains \"${s}\")"],
        [for s in local.waf_probe_path_ends : "ends_with(${local.waf_path}, \"${s}\")"],
        [for s in local.waf_probe_queries : "(${local.waf_query} contains \"${s}\")"],
        ["any(lower(http.request.headers[\"content-encoding\"][*])[*] contains \"br\")"],
      ))
      action = "block"
    },
    # Only used from the Netherlands and Brazil.
    {
      ref         = "geo_block_media"
      description = "Media apps only from NL and BR"
      expression  = "(starts_with(${local.waf_host}, \"jellyfin.atoca.house\") or starts_with(${local.waf_host}, \"seerr.atoca.house\")) and not ip.src.country in {\"NL\" \"BR\"}"
      action      = "block"
    },
    # A browser passes this once and carries on. Servers can't, so the OIDC
    # endpoints that other services call directly are left out.
    {
      ref         = "geo_challenge_login"
      description = "Challenge sign-in pages outside NL and BR"
      expression  = "(starts_with(${local.waf_host}, \"auth.atoca.house\") or starts_with(${local.waf_host}, \"id.atoca.house\")) and not ip.src.country in {\"NL\" \"BR\"} and not starts_with(http.request.uri.path, \"/api/oidc/\") and not starts_with(http.request.uri.path, \"/.well-known/\") and not http.request.uri.path eq \"/jwks.json\" and not starts_with(http.request.uri.path, \"/cdn-cgi/\")"
      action      = "managed_challenge"
    },
  ]
}

# The one rate limit of the free plan: it can only match on path, count per IP
# and Cloudflare location, over 10 seconds.
resource "cloudflare_ruleset" "ratelimit" {
  zone_id = var.zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_ratelimit"

  rules = [{
    ref         = "login_ratelimit"
    description = "Login attempts"
    expression  = "starts_with(lower(http.request.uri.path), \"/api/firstfactor\") or starts_with(lower(http.request.uri.path), \"/api/secondfactor/\") or starts_with(lower(http.request.uri.path), \"/api/reset-password/\") or starts_with(lower(http.request.uri.path), \"/api/webauthn/login/\") or starts_with(lower(http.request.uri.path), \"/users/authenticatebyname\") or lower(http.request.uri.path) in {\"/quickconnect/initiate\" \"/quickconnect/authorize\" \"/api/v1/auth/jellyfin\" \"/api/v1/auth/local\" \"/api/v1/auth/plex\"}"
    action      = "block"
    ratelimit = {
      characteristics     = ["cf.colo.id", "ip.src"]
      period              = 10
      requests_per_period = 10
      mitigation_timeout  = 10
    }
  }]
}

resource "cloudflare_zone_dnssec" "atoca_house" {
  zone_id = var.zone_id
  status  = "active"
}
