#!/usr/bin/env bash
# Build the add-on and run it behind stand-ins for the Home Assistant
# Supervisor and Ingress. Needs Docker, curl and jq on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."

entry=/api/hassio_ingress/Smoke_Test-123
password="smoke-test-only-$RANDOM$RANDOM"
work="$(mktemp -d)"

cleanup() {
    status=$?
    if [ "$status" -ne 0 ]; then
        echo "---- add-on log"
        docker logs smoke-addon 2>&1 | tail -n 60 || true
        echo "---- stand-ins"
        docker ps -a --format '{{.Names}} {{.Status}} {{.Ports}}' || true
        docker logs smoke-ha 2>&1 | tail -n 20 || true
        curl -sv --max-time 10 -o /dev/null "$ingress/health" || true
    fi
    docker rm -f smoke-addon smoke-ha smoke-supervisor >/dev/null 2>&1 || true
    docker volume rm smoke-config >/dev/null 2>&1 || true
    docker network rm smoke-net >/dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

fail() { echo "FAIL: $*"; exit 1; }
pass() { echo "ok: $*"; }

mkdir "$work/data"
jq -n --arg p "$password" '{
    movies_path: "/media/movies", series_path: "/media/tv", anime_path: "/media/anime",
    puid: 0, pgid: 0, umask: "022", log_level: "info",
    admin_password: $p, public_url: "", env_vars: []
}' > "$work/data/options.json"

cat > "$work/supervisor.conf" <<EOF
events {}
http { server { listen 80;
  location = /addons/self/info {
    if (\$http_authorization != "Bearer smoke-token") { return 401; }
    default_type application/json;
    return 200 '{"result":"ok","data":{"ingress_entry":"$entry"}}';
  }
} }
EOF

# Strips the prefix and sends the headers Home Assistant's Ingress sends.
cat > "$work/ha.conf" <<EOF
events {}
http {
  map \$http_upgrade \$conn_upgrade { default upgrade; '' close; }
  server {
    listen 80;
    location $entry/ {
      proxy_pass http://smoke-addon:8099/;
      proxy_http_version 1.1;
      proxy_set_header Upgrade \$http_upgrade;
      proxy_set_header Connection \$conn_upgrade;
      proxy_set_header Host internal.invalid;
      proxy_set_header X-Forwarded-Host \$http_host;
      proxy_set_header X-Forwarded-For \$remote_addr;
      proxy_set_header X-Forwarded-Proto https;
    }
  }
}
EOF

docker build -q -t scryer-addon-smoke scryer >/dev/null
# 172.30.32.2 is the only address the add-on accepts on its ingress port.
docker network create --subnet 172.30.32.0/23 smoke-net >/dev/null
docker run -d --name smoke-supervisor --network smoke-net --network-alias supervisor \
    --ip 172.30.32.10 -v "$work/supervisor.conf:/etc/nginx/nginx.conf:ro" nginx:alpine >/dev/null
docker run -d --name smoke-addon --init --network smoke-net --ip 172.30.32.11 \
    -p 127.0.0.1:18080:8080 -e SUPERVISOR_TOKEN=smoke-token \
    -v smoke-config:/config -v "$work/data:/data:ro" scryer-addon-smoke >/dev/null
docker run -d --name smoke-ha --network smoke-net --ip 172.30.32.2 \
    -p 127.0.0.1:18123:80 -v "$work/ha.conf:/etc/nginx/nginx.conf:ro" nginx:alpine >/dev/null

direct=http://127.0.0.1:18080
ingress=http://127.0.0.1:18123$entry

wait_for_log() {
    for _ in $(seq 1 120); do
        docker logs smoke-addon 2>&1 | grep -q "$1" && return 0
        sleep 1
    done
    fail "did not see '$1' in the log"
}
status_of() { curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$@" || true; }
expect() {
    local want="$1" got
    got="$(status_of "$2")"
    [ "$got" = "$want" ] || fail "$2 returned $got, expected $want"
    pass "$3"
}
login() {
    jq -n --arg p "$1" '{query: "mutation($p: String!) { login(input: {username: \"admin\", password: $p}) { __typename } }", variables: {p: $p}}' |
        curl -s --max-time 20 -H 'Content-Type: application/json' -d @- "$ingress/graphql"
}
websocket() {
    curl -s -i --max-time 4 \
        -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
        -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' \
        -H 'Sec-WebSocket-Protocol: graphql-transport-ws' \
        -H "Origin: $1" "$ingress/graphql/ws" | head -n 1 || true
}

wait_for_log "First-run setup complete"
pass "first-run setup completed"

# Both published ports have to be listening before they are checked.
for url in "$ingress/health" "$direct/health"; do
    for _ in $(seq 1 60); do
        [ "$(status_of "$url")" = 200 ] && break
        sleep 1
    done
done

expect 200 "$ingress/" "web UI loads through ingress"
expect 200 "$direct/health" "health check works on the direct port"
expect 302 "$direct/" "direct port redirects browsers"

page="$(curl -s --max-time 20 "$ingress/")"
asset="$(printf '%s' "$page" | grep -oE 'assets/[A-Za-z0-9_-]+\.js' | head -n 1 || true)"
[ -n "$asset" ] || fail "no script found in the web page"
expect 200 "$ingress/$asset" "web UI script loads through ingress"

login "$password" | jq -e '.data.login' >/dev/null || fail "admin_password cannot sign in"
pass "admin_password signs in"
login "not-the-password" | jq -e '.data.login' >/dev/null 2>&1 && fail "a wrong password signed in"
pass "a wrong password is refused"

reply="$(websocket https://127.0.0.1:18123)"
[[ "$reply" == *" 101 "* ]] || fail "WebSocket did not connect: $reply"
pass "WebSocket connects through ingress"
reply="$(websocket https://evil.example)"
[[ "$reply" == *" 403 "* ]] || fail "WebSocket from a foreign origin: $reply"
pass "WebSocket from a foreign origin is refused"

refused="$(docker exec smoke-supervisor wget -qSO /dev/null http://smoke-addon:8099/ 2>&1 || true)"
[[ "$refused" == *" 403 "* ]] || fail "ingress port answered an address other than the Supervisor's"
pass "ingress port refuses other addresses"

docker restart smoke-addon >/dev/null
for _ in $(seq 1 60); do
    [ "$(status_of "$direct/health")" = 200 ] && break
    sleep 1
done
login "$password" | jq -e '.data.login' >/dev/null || fail "cannot sign in after a restart"
pass "sign-in survives a restart"

echo "All checks passed."
