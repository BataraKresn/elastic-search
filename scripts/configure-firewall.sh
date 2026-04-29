#!/bin/bash

set -euo pipefail

# Firewall configuration for Elasticsearch + monitoring access (UFW)
# Idempotent: removes conflicting rules first, then applies final ordered rules.

TAILSCALE_SUBNET="100.64.0.0/10"
TAILSCALE_SERVER_IP="100.105.46.41"
BLOCKED_IP="45.76.156.136"

SSH_PORT="2438"
ELASTICSEARCH_HTTP_PORT="9200"
ELASTICSEARCH_TRANSPORT_PORT="9300"
TAILSCALE_UDP_PORT="41641"
MONITORING_PORTS=("9114" "9100" "8080")

if [[ "${EUID}" -ne 0 ]]; then
    echo "Please run as root (sudo)."
    exit 1
fi

if ! command -v ufw >/dev/null 2>&1; then
    echo "UFW is not installed. Install it first and rerun this script."
    exit 1
fi

echo "=== Configuring UFW for Elasticsearch + monitoring (Tailscale only) ==="

delete_rules_by_pattern() {
    local pattern="$1"
    mapfile -t rule_numbers < <(
        ufw status numbered | awk -v pat="${pattern}" '
            match($0, /^\[[[:space:]]*([0-9]+)\]/, m) {
                if ($0 ~ pat) {
                    print m[1]
                }
            }
        ' | sort -rn
    )

    if [[ "${#rule_numbers[@]}" -gt 0 ]]; then
        for n in "${rule_numbers[@]}"; do
            ufw --force delete "${n}" >/dev/null
        done
    fi
}

echo "Cleaning conflicting/legacy rules..."
delete_rules_by_pattern "(^|[[:space:]])${SSH_PORT}(/tcp)?([[:space:]]|$)"
delete_rules_by_pattern "(^|[[:space:]])${ELASTICSEARCH_HTTP_PORT}(/tcp)?([[:space:]]|$)"
delete_rules_by_pattern "(^|[[:space:]])${ELASTICSEARCH_TRANSPORT_PORT}(/tcp)?([[:space:]]|$)"
delete_rules_by_pattern "(^|[[:space:]])${TAILSCALE_UDP_PORT}/udp([[:space:]]|$)"

for p in "${MONITORING_PORTS[@]}"; do
    delete_rules_by_pattern "(^|[[:space:]])${p}(/tcp)?([[:space:]]|$)"
done

delete_rules_by_pattern "${BLOCKED_IP}"

echo "Applying default policies..."
ufw --force default deny incoming >/dev/null
ufw --force default allow outgoing >/dev/null

echo "Applying final allow/deny rules..."
ufw deny from "${BLOCKED_IP}" comment "Block known bad IP" >/dev/null

# SSH only via Tailscale.
ufw allow from "${TAILSCALE_SUBNET}" to any port "${SSH_PORT}" proto tcp comment "SSH ${SSH_PORT} - Tailscale only" >/dev/null

# Elasticsearch API and transport.
ufw allow from "${TAILSCALE_SUBNET}" to any port "${ELASTICSEARCH_HTTP_PORT}" proto tcp comment "Elasticsearch API - Tailscale only" >/dev/null
ufw allow from "172.16.0.0/12" to any port "${ELASTICSEARCH_TRANSPORT_PORT}" proto tcp comment "Elasticsearch transport - Docker/private" >/dev/null

# Monitoring exporters: allow from Tailscale + localhost.
for p in "${MONITORING_PORTS[@]}"; do
    ufw allow from "${TAILSCALE_SUBNET}" to any port "${p}" proto tcp comment "Metrics ${p} - Tailscale only" >/dev/null
    ufw allow from "127.0.0.1" to any port "${p}" proto tcp comment "Metrics ${p} - localhost" >/dev/null
done

# Tailscale UDP port: open to subnet only.
ufw allow from "${TAILSCALE_SUBNET}" to any port "${TAILSCALE_UDP_PORT}" proto udp comment "Tailscale UDP ${TAILSCALE_UDP_PORT}" >/dev/null

ufw --force enable >/dev/null

echo ""
echo "Firewall rules applied successfully."
echo "Server Tailscale IP: ${TAILSCALE_SERVER_IP}"
echo ""
echo "Current UFW rules:"
ufw status numbered