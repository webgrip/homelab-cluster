locals {
  scope_mappings = {
    groups = {
      scope_name  = "groups"
      description = "Every group the user is in, for applications that map groups to roles."
      expression  = <<-EOT
        return {
            "groups": [group.name for group in request.user.ak_groups.all()],
        }
      EOT
    }
    litellm-role = {
      scope_name  = "litellm_role"
      description = "Emits litellm_role (proxy_admin for homelab-admins, else internal_user)."
      expression  = <<-EOT
        if request.user.ak_groups.filter(name="homelab-admins").exists():
            return {"litellm_role": "proxy_admin"}
        return {"litellm_role": "internal_user"}
      EOT
    }
    vikunja-groups = {
      scope_name  = "vikunja_groups"
      description = "Emits vikunja_groups, the teams Vikunja syncs at every sign-in; homelab-users is the team the shared boards are given to."
      expression  = <<-EOT
        return {
            "vikunja_groups": [
                {"name": group.name, "oidcID": group.name}
                for group in request.user.ak_groups.filter(name__in=["homelab-users"])
            ],
        }
      EOT
    }
    ploeg-read = {
      scope_name  = "ploeg:read"
      description = "Read Ploeg through ploeg-mcp; carries the groups that map a person to an operator consumer."
      expression  = <<-EOT
        return {
            "groups": [group.name for group in request.user.ak_groups.all()],
        }
      EOT
    }
    unfold-kubernetes = {
      scope_name  = "unfold_kubernetes"
      description = "Emits unfold_groups, the Unfold production cluster groups its API server maps to RBAC; no other group reaches that cluster."
      expression  = <<-EOT
        return {
            "unfold_groups": [
                group.name
                for group in request.user.ak_groups.filter(name__in=["unfold-admins", "unfold-viewers"])
            ],
        }
      EOT
    }
    unfold-mcp = {
      scope_name  = "unfold:mcp"
      description = "Use Unfold's MCP tools as yourself; carries the groups Unfold maps to a role."
      expression  = <<-EOT
        return {
            "groups": [group.name for group in request.user.ak_groups.all()],
        }
      EOT
    }
  }

  oauth_applications = {
    grafana = {
      provider_name          = "grafana-oidc"
      app_name               = "Grafana"
      description            = "Grafana login via Authentik OIDC."
      launch_url             = "https://grafana.${var.SECRET_DOMAIN}"
      client_id              = data.vault_kv_secret_v2.oidc_client["grafana"].data["GF_AUTH_GENERIC_OAUTH_CLIENT_ID"]
      client_secret          = data.vault_kv_secret_v2.oidc_client["grafana"].data["GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET"]
      client_type            = "confidential"
      signing_key            = false
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://grafana.${var.SECRET_DOMAIN}/login/generic_oauth" }]
      extra_scopes           = ["groups"]
    }
    backstage = {
      provider_name = "backstage-oidc"
      app_name      = "Backstage"
      description   = "Backstage developer portal login via Authentik OIDC."
      launch_url    = "https://backstage.${var.SECRET_DOMAIN}"
      client_id     = data.vault_kv_secret_v2.oidc_client["backstage"].data["AUTH_OIDC_CLIENT_ID"]
      client_secret = data.vault_kv_secret_v2.oidc_client["backstage"].data["AUTH_OIDC_CLIENT_SECRET"]
      client_type   = "confidential"
      signing_key   = false
      grant_types   = ["authorization_code", "refresh_token"]
      redirects     = [{ matching_mode = "strict", url = "https://backstage.${var.SECRET_DOMAIN}/api/auth/oidc/handler/frame" }]
      extra_scopes  = []
    }
    forgejo = {
      provider_name          = "forgejo-oidc"
      app_name               = "Forgejo"
      description            = "Forgejo git hosting login via Authentik OIDC."
      launch_url             = "https://forgejo.${var.SECRET_DOMAIN}"
      client_id              = data.vault_kv_secret_v2.oidc_client["forgejo"].data["key"]
      client_secret          = data.vault_kv_secret_v2.oidc_client["forgejo"].data["secret"]
      client_type            = "confidential"
      signing_key            = false
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://forgejo.${var.SECRET_DOMAIN}/user/oauth2/authentik/callback" }]
      extra_scopes           = ["groups"]
    }
    openbao = {
      provider_name          = "openbao-oidc"
      app_name               = "OpenBao"
      description            = "OpenBao secrets manager login via Authentik OIDC."
      launch_url             = "https://openbao.${var.SECRET_DOMAIN}"
      client_id              = "openbao"
      client_secret          = null
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects = [
        { matching_mode = "strict", url = "https://openbao.${var.SECRET_DOMAIN}/ui/vault/auth/oidc/oidc/callback" },
        { matching_mode = "strict", url = "http://localhost:8250/oidc/callback" },
      ]
      extra_scopes = ["groups"]
    }
    harbor = {
      provider_name          = "harbor-oidc"
      app_name               = "Harbor"
      description            = "Harbor container registry login via Authentik OIDC."
      launch_url             = "https://harbor.${var.SECRET_DOMAIN}"
      client_id              = "harbor"
      client_secret          = data.vault_kv_secret_v2.oidc_client["harbor"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://harbor.${var.SECRET_DOMAIN}/c/oidc/callback" }]
      extra_scopes           = ["groups"]
    }
    vikunja = {
      provider_name = "vikunja-oidc"
      app_name      = "Vikunja"
      description   = "Vikunja task management login via Authentik OIDC."
      launch_url    = "https://vikunja.${var.SECRET_DOMAIN}"
      client_id     = "vikunja"
      client_secret = data.vault_kv_secret_v2.oidc_client["vikunja"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code", "refresh_token"]
      redirects     = [{ matching_mode = "strict", url = "https://vikunja.${var.SECRET_DOMAIN}/auth/openid/authentik" }]
      extra_scopes  = ["vikunja-groups"]
    }
    litellm = {
      provider_name          = "litellm-oidc"
      app_name               = "LiteLLM"
      description            = "LiteLLM proxy Admin UI login via Authentik OIDC."
      launch_url             = "https://litellm.${var.SECRET_DOMAIN}/ui"
      client_id              = "litellm"
      client_secret          = data.vault_kv_secret_v2.oidc_client["litellm"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://litellm.${var.SECRET_DOMAIN}/sso/callback" }]
      extra_scopes           = ["litellm-role"]
    }
    cloudflare-access = {
      provider_name = "cloudflare-access-oidc"
      app_name      = "Cloudflare Access"
      description   = "Cloudflare Access login for the staging sites via Authentik OIDC."
      launch_url    = "https://staging.twente.dev"
      client_id     = "cloudflare-access"
      client_secret = data.vault_kv_secret_v2.oidc_client["cloudflare-access"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code", "refresh_token"]
      redirects     = [{ matching_mode = "strict", url = "https://webgrip.cloudflareaccess.com/cdn-cgi/access/callback" }]
      extra_scopes  = []
    }
    unfold = {
      provider_name          = "unfold-oidc"
      app_name               = "Unfold"
      description            = "Human workbench for Ploeg and remote agent workspaces."
      launch_url             = "https://unfold.${var.SECRET_DOMAIN}"
      client_id              = "unfold"
      client_secret          = null
      client_type            = "public"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://unfold.${var.SECRET_DOMAIN}/api/auth/oidc/callback" }]
      extra_scopes           = ["groups"]
      adopt                  = false
    }
    unfold-staging = {
      provider_name          = "unfold-staging-oidc"
      app_name               = "Unfold staging"
      description            = "Unfold staging on the Unfold cluster, until its own identity broker runs."
      launch_url             = "https://staging-app.unfoldhq.dev"
      client_id              = "unfold-staging"
      client_secret          = null
      client_type            = "public"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://staging-app.unfoldhq.dev/api/auth/oidc/callback" }]
      extra_scopes           = ["groups"]
      adopt                  = false
    }
    ploeg-mcp = {
      provider_name         = "ploeg-mcp-oauth"
      app_name              = "Ploeg MCP"
      description           = "Ploeg's read-only MCP tools for Claude Code, VS Code and Cursor."
      launch_url            = null
      client_id             = "ploeg-mcp"
      client_secret         = null
      client_type           = "public"
      signing_key           = true
      grant_types           = ["authorization_code", "refresh_token"]
      access_token_validity = "minutes=10"
      redirects = [
        { matching_mode = "regex", url = "^http://(localhost|127\\.0\\.0\\.1):[0-9]+/callback$" },
        { matching_mode = "strict", url = "http://127.0.0.1:33418" },
        { matching_mode = "strict", url = "http://127.0.0.1:33418/" },
        { matching_mode = "strict", url = "https://vscode.dev/redirect" },
        { matching_mode = "strict", url = "http://localhost:8787/callback" },
      ]
      extra_scopes = ["ploeg-read", "groups"]
      adopt        = false
    }
    ploeg-mcp-confirm = {
      provider_name = "ploeg-mcp-confirm-oidc"
      app_name      = "Ploeg MCP action confirmation"
      description   = "Fresh sign-in on ploeg-mcp's confirmation page before an agent's Ploeg action runs (ploeg ADR-0153)."
      launch_url    = null
      client_id     = "ploeg-mcp-confirm"
      client_secret = data.vault_kv_secret_v2.oidc_client["ploeg-mcp-confirm"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code"]
      redirects     = [{ matching_mode = "strict", url = "https://mcp-ploeg.${var.SECRET_DOMAIN}/confirmations/callback" }]
      extra_scopes  = []
      adopt         = false
    }
    unfold-mcp = {
      provider_name         = "unfold-mcp-oauth"
      app_name              = "Unfold MCP"
      description           = "Unfold's MCP tools for Claude Code, claude.ai, VS Code and Cursor, as the signed-in person."
      launch_url            = null
      client_id             = "unfold-mcp"
      client_secret         = null
      client_type           = "public"
      signing_key           = true
      grant_types           = ["authorization_code", "refresh_token"]
      access_token_validity = "minutes=10"
      redirects = [
        { matching_mode = "regex", url = "^http://(localhost|127\\.0\\.0\\.1):[0-9]+/callback$" },
        { matching_mode = "strict", url = "http://127.0.0.1:33418" },
        { matching_mode = "strict", url = "http://127.0.0.1:33418/" },
        { matching_mode = "strict", url = "https://vscode.dev/redirect" },
        { matching_mode = "strict", url = "http://localhost:8787/callback" },
        { matching_mode = "strict", url = "https://claude.ai/api/mcp/auth_callback" },
      ]
      extra_scopes = ["unfold-mcp", "groups"]
      adopt        = false
    }
    unfold-kubernetes = {
      provider_name          = "unfold-kubernetes-oidc"
      app_name               = "Unfold Kubernetes API"
      description            = "kubectl and k9s sign-in to the Unfold production cluster through kubelogin, as yourself."
      launch_url             = null
      client_id              = "unfold-kubernetes"
      client_secret          = null
      client_type            = "public"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      access_token_validity  = "minutes=15"
      refresh_token_validity = "hours=12"
      redirects = [
        { matching_mode = "strict", url = "http://localhost:8000" },
        { matching_mode = "strict", url = "http://localhost:18000" },
        { matching_mode = "strict", url = "https://headlamp.ops.unfoldhq.dev/oidc-callback" },
      ]
      extra_scopes     = ["unfold-kubernetes"]
      passkey_required = true
      adopt            = false
    }
    unfold-headscale = {
      provider_name         = "unfold-headscale-oidc"
      app_name              = "Unfold tailnet"
      description           = "Join a device to the Unfold tailnet: Headscale's browser login, confirmed with a passkey."
      launch_url            = null
      client_id             = "unfold-headscale"
      client_secret         = data.vault_kv_secret_v2.oidc_client["unfold-headscale"].data["client_secret"]
      client_type           = "confidential"
      signing_key           = true
      grant_types           = ["authorization_code"]
      access_token_validity = "minutes=5"
      redirects             = [{ matching_mode = "strict", url = "https://headscale.${var.SECRET_DOMAIN}/oidc/callback" }]
      extra_scopes          = ["groups"]
      passkey_required      = true
      adopt                 = false
    }
    unfold-consoles = {
      provider_name          = "unfold-consoles-oidc"
      app_name               = "Unfold consoles"
      description            = "Hubble UI and Policy Reporter on the Unfold production cluster, behind oauth2-proxy, over the Unfold tailnet."
      launch_url             = "https://hubble.ops.unfoldhq.dev"
      client_id              = "unfold-consoles"
      client_secret          = data.vault_kv_secret_v2.oidc_client["unfold-consoles"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      access_token_validity  = "minutes=15"
      refresh_token_validity = "hours=12"
      redirects = [
        { matching_mode = "strict", url = "https://hubble.ops.unfoldhq.dev/oauth2/callback" },
        { matching_mode = "strict", url = "https://policy-reporter.ops.unfoldhq.dev/oauth2/callback" },
      ]
      extra_scopes = ["unfold-kubernetes"]
      adopt        = false
    }
    unfold-grafana = {
      provider_name          = "unfold-grafana-oidc"
      app_name               = "Unfold Grafana"
      description            = "Unfold production's own dashboards, metrics and logs, at grafana.ops.unfoldhq.dev on the Unfold tailnet, confirmed with a passkey."
      launch_url             = "https://grafana.ops.unfoldhq.dev/"
      client_id              = "unfold-grafana"
      client_secret          = data.vault_kv_secret_v2.oidc_client["unfold-grafana"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://grafana.ops.unfoldhq.dev/login/generic_oauth" }]
      extra_scopes           = ["groups"]
      passkey_required       = true
      adopt                  = false
    }
    longhorn = {
      provider_name          = "longhorn-oidc"
      app_name               = "Longhorn"
      description            = "Block storage administration; deletes volumes and repoints backups."
      launch_url             = "https://longhorn.${var.SECRET_DOMAIN}"
      client_id              = "longhorn"
      client_secret          = data.vault_kv_secret_v2.oidc_client["longhorn"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://longhorn.${var.SECRET_DOMAIN}/oauth2/callback" }]
      extra_scopes           = []
      adopt                  = false
    }
    geldzaken = {
      provider_name          = "geldzaken-oidc"
      app_name               = "Geldzaken"
      description            = "Personal budget dashboard and its Actual bank sync; private financial records."
      launch_url             = "https://geld.${var.SECRET_DOMAIN}"
      client_id              = "geldzaken"
      client_secret          = data.vault_kv_secret_v2.oidc_client["geldzaken"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects = [
        { matching_mode = "strict", url = "https://geld.${var.SECRET_DOMAIN}/oauth2/callback" },
        { matching_mode = "strict", url = "https://actual.${var.SECRET_DOMAIN}/oauth2/callback" },
      ]
      extra_scopes     = []
      passkey_required = true
      adopt            = false
    }
    huis = {
      provider_name = "huis-oidc"
      app_name      = "Huis"
      description   = "3D floor plan, photos and measurements of a person's own houses."
      launch_url    = "https://plattegrond-proef.ryan-69c.workers.dev/huizen/"
      client_id     = "huis"
      client_secret = null
      client_type   = "public"
      signing_key   = true
      grant_types   = ["authorization_code"]
      redirects     = [{ matching_mode = "strict", url = "https://plattegrond-proef.ryan-69c.workers.dev/inloggen/terug" }]
      extra_scopes  = []
      adopt         = false
    }
    cluster-dashboards = {
      provider_name = "cluster-dashboards-oidc"
      app_name      = "Cluster dashboards"
      description   = "Flux, VictoriaLogs, Prometheus, Alertmanager and Policy Reporter, read-only."
      launch_url    = null
      client_id     = "cluster-dashboards"
      client_secret = data.vault_kv_secret_v2.oidc_client["cluster-dashboards"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code", "refresh_token"]
      redirects = [
        { matching_mode = "strict", url = "https://gitops.${var.SECRET_DOMAIN}/oauth2/callback" },
        { matching_mode = "strict", url = "https://victorialogs.${var.SECRET_DOMAIN}/oauth2/callback" },
        { matching_mode = "strict", url = "https://prometheus.${var.SECRET_DOMAIN}/oauth2/callback" },
        { matching_mode = "strict", url = "https://alertmanager.${var.SECRET_DOMAIN}/oauth2/callback" },
        { matching_mode = "strict", url = "https://policy-reporter.${var.SECRET_DOMAIN}/oauth2/callback" },
      ]
      extra_scopes = []
      adopt        = false
    }
    omnigraph-explorer = {
      provider_name = "omnigraph-explorer-oidc"
      app_name      = "Omnigraph Explorer"
      description   = "Read-only visual explorer over the brain, memory and webgrip graphs."
      launch_url    = "https://graph.${var.SECRET_DOMAIN}"
      client_id     = "omnigraph-explorer"
      client_secret = data.vault_kv_secret_v2.oidc_client["omnigraph-explorer"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code", "refresh_token"]
      redirects     = [{ matching_mode = "strict", url = "https://graph.${var.SECRET_DOMAIN}/oauth2/callback" }]
      extra_scopes  = []
      adopt         = false
    }
    omnigraph-review = {
      provider_name          = "omnigraph-review-oidc"
      app_name               = "Omnigraph Review"
      description            = "Review, merge and reject agent branches on the brain, memory and webgrip graphs."
      launch_url             = "https://graph-review.${var.SECRET_DOMAIN}"
      client_id              = "omnigraph-review"
      client_secret          = data.vault_kv_secret_v2.oidc_client["omnigraph-review"].data["client_secret"]
      client_type            = "confidential"
      signing_key            = true
      grant_types            = ["authorization_code", "refresh_token"]
      refresh_token_validity = "hours=12"
      redirects              = [{ matching_mode = "strict", url = "https://graph-review.${var.SECRET_DOMAIN}/oauth2/callback" }]
      extra_scopes           = []
      adopt                  = false
    }
    open-webui = {
      provider_name = "open-webui-oidc"
      app_name      = "Open WebUI"
      description   = "Chat over LiteLLM with the brain and memory graphs as tools."
      launch_url    = "https://chat.${var.SECRET_DOMAIN}"
      client_id     = "open-webui"
      client_secret = data.vault_kv_secret_v2.oidc_client["open-webui"].data["client_secret"]
      client_type   = "confidential"
      signing_key   = true
      grant_types   = ["authorization_code", "refresh_token"]
      redirects = [
        { matching_mode = "strict", url = "https://chat.${var.SECRET_DOMAIN}/oauth/oidc/callback" },
        { matching_mode = "strict", url = "https://chat.${var.SECRET_DOMAIN}/oauth2/callback" },
      ]
      extra_scopes = ["groups"]
      adopt        = false
    }
  }

  adopted_applications = { for k, app in local.oauth_applications : k => app if lookup(app, "adopt", true) }

  application_gates = {
    for app, groups in module.model.application_gates : app => [
      for index, group in groups : { key = "${app}/${group}", app = app, group = group, order = index }
    ]
  }

  gate_bindings = { for b in flatten(values(local.application_gates)) : b.key => b }
}

resource "authentik_property_mapping_provider_scope" "app" {
  for_each    = local.scope_mappings
  name        = each.key
  scope_name  = each.value.scope_name
  description = each.value.description
  expression  = each.value.expression
}

resource "authentik_provider_oauth2" "app" {
  for_each = local.oauth_applications

  name                   = each.value.provider_name
  client_id              = each.value.client_id
  client_secret          = each.value.client_secret
  client_type            = each.value.client_type
  grant_types            = each.value.grant_types
  access_token_validity  = lookup(each.value, "access_token_validity", "hours=1")
  refresh_token_validity = lookup(each.value, "refresh_token_validity", "days=30")
  authentication_flow    = var.google_login ? authentik_flow.webgrip_authentication[0].uuid : data.authentik_flow.authentication.id
  authorization_flow     = lookup(each.value, "passkey_required", false) ? authentik_flow.passkey_authorization.uuid : data.authentik_flow.authorization_implicit_consent.id
  invalidation_flow      = data.authentik_flow.invalidation.id
  signing_key            = each.value.signing_key ? data.authentik_certificate_key_pair.self_signed.id : null

  allowed_redirect_uris = [for redirect in each.value.redirects : merge({ redirect_uri_type = "authorization" }, redirect)]

  property_mappings = concat(
    data.authentik_property_mapping_provider_scope.standard.ids,
    [for scope in each.value.extra_scopes : authentik_property_mapping_provider_scope.app[scope].id],
  )
}

resource "authentik_application" "app" {
  for_each = local.oauth_applications

  name               = each.value.app_name
  slug               = each.key
  protocol_provider  = authentik_provider_oauth2.app[each.key].id
  meta_description   = each.value.description
  meta_launch_url    = each.value.launch_url
  open_in_new_tab    = true
  policy_engine_mode = "any"
}

resource "authentik_policy_binding" "gate" {
  for_each = local.gate_bindings

  target  = local.application_uuids[each.value.app]
  group   = local.group_ids[each.value.group]
  order   = each.value.order
  enabled = true
}
