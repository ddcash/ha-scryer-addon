#!/bin/sh
# Turn Home Assistant add-on options into Scryer environment variables,
# then hand over to the upstream launcher.
set -eu

OPTIONS="${OPTIONS_FILE:-/data/options.json}"
LAUNCHER="${LAUNCHER:-/opt/scryer/scryer-launcher}"

opt() { jq -r --arg k "$1" '.[$k] // empty' "$OPTIONS"; }

PUID="$(opt puid)"
PGID="$(opt pgid)"
UMASK="$(opt umask)"
RUST_LOG="$(opt log_level)"
SCRYER_MOVIES_PATH="$(opt movies_path)"
SCRYER_SERIES_PATH="$(opt series_path)"
SCRYER_ANIME_PATH="$(opt anime_path)"
export PUID PGID UMASK RUST_LOG SCRYER_MOVIES_PATH SCRYER_SERIES_PATH SCRYER_ANIME_PATH

# Optional values stay unset when empty so Scryer keeps its own defaults.
public_url="$(opt public_url)"
if [ -n "$public_url" ]; then
    export SCRYER_PUBLIC_URL="$public_url"
fi

# Extra variables. Base64 keeps spaces, quotes and newlines in values intact.
for entry in $(jq -r '.env_vars[]? | @base64' "$OPTIONS"); do
    name="$(printf '%s' "$entry" | base64 -d | jq -r '.name')"
    value="$(printf '%s' "$entry" | base64 -d | jq -r '.value')"
    export "$name=$value"
done

# Missing library folders are a warning, not a reason to stop.
for dir in "$SCRYER_MOVIES_PATH" "$SCRYER_SERIES_PATH" "$SCRYER_ANIME_PATH"; do
    mkdir -p "$dir" 2>/dev/null || echo "warning: cannot create $dir"
done

# Home Assistant Ingress strips its path prefix, but Scryer must see the prefix.
# Serve Scryer under that path and let nginx put it back.
entry="${INGRESS_ENTRY:-}"
if [ -z "$entry" ]; then
    entry="$(wget -qO- --header "Authorization: Bearer ${SUPERVISOR_TOKEN:-}" \
        http://supervisor/addons/self/info | jq -r '.data.ingress_entry // empty')" || entry=""
fi
entry="${entry%/}"
case "$entry" in
    /*) ;;
    *) echo "error: could not get the ingress path from the Supervisor" >&2; exit 1 ;;
esac

export SCRYER_BASE_PATH="$entry"
export SCRYER_BIND=127.0.0.1:8081

# Only the Supervisor's ingress gateway may use the ingress port.
sed -e "s|@ENTRY@|$entry|g" \
    -e "s|@ALLOW@|${INGRESS_ALLOW:-172.30.32.2}|g" \
    "${NGINX_TEMPLATE:-/etc/scryer-nginx.conf.template}" > /tmp/nginx.conf
nginx -t -q -c /tmp/nginx.conf
nginx -c /tmp/nginx.conf &

# Scryer's own first-run screen is blocked while it is served under a path
# (all it returns is INITIAL_AUTH_REQUIRED), so finish setup from here using
# the admin_password option.
first_run_setup() {
    url="http://127.0.0.1:8081$entry/graphql"
    gql() {
        wget -qO- --header 'Content-Type: application/json' --post-data "$1" "$url" 2>/dev/null
    }

    stage=""
    tries=0
    while [ "$tries" -lt 120 ]; do
        reply="$(gql '{"query":"{authRuntimeState{initialAuthenticationStage}}"}')" &&
            stage="$(printf '%s' "$reply" | jq -r '.data.authRuntimeState.initialAuthenticationStage // "complete"')" &&
            break
        tries=$((tries + 1))
        sleep 1
    done

    case "$stage" in
        complete) return 0 ;;
        choice) ;;
        *)
            echo "warning: first-run setup is not complete (stage: ${stage:-unknown})"
            return 0
            ;;
    esac

    if [ -z "$(opt admin_password)" ]; then
        echo "ACTION NEEDED: set admin_password in the add-on options, then restart."
        return 0
    fi

    body="$(jq -c '{
        query: "mutation($input: CompleteInitialAuthenticationInput!) { completeInitialAuthentication(input: $input) { __typename } }",
        variables: {input: {mode: "PASSWORD", password: .admin_password, acknowledgeNoAuthentication: false}}
    }' "$OPTIONS")"
    reply="$(gql "$body")" || reply=""
    if printf '%s' "$reply" | jq -e '.data.completeInitialAuthentication' >/dev/null 2>&1; then
        echo "First-run setup complete. Sign in as admin with your admin_password."
    else
        message="$(printf '%s' "$reply" | jq -r '.errors[0].message // empty' 2>/dev/null)" || message=""
        echo "error: first-run setup failed: ${message:-no reply from Scryer}"
    fi
}
first_run_setup &

exec "$LAUNCHER" "$@"
