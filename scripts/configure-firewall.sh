#!/bin/bash

# Firewall configuration untuk akses Tailscale only
# Script ini akan mengonfigurasi iptables untuk hanya mengizinkan akses dari IP Tailscale

TAILSCALE_IP="100.105.46.41"
ELASTICSEARCH_PORT="9200"

echo "=== Configuring Firewall for Elasticsearch Tailscale Access ==="

# Backup existing iptables rules
echo "Backing up existing iptables rules..."
iptables-save > /etc/iptables.backup.$(date +%Y%m%d_%H%M%S)

# Allow loopback traffic
iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

# Allow established and related connections
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

# Allow SSH (important for remote access)
iptables -A INPUT -p tcp --dport 2438-j ACCEPT

# Allow Docker internal communication
iptables -A INPUT -i docker0 -j ACCEPT
iptables -A INPUT -i br-+ -j ACCEPT

# Allow Elasticsearch port only from Tailscale IP
iptables -A INPUT -p tcp --dport ${ELASTICSEARCH_PORT} -s ${TAILSCALE_IP} -j ACCEPT

# Allow Elasticsearch transport port (9300) for cluster communication
iptables -A INPUT -p tcp --dport 9300 -s 172.16.0.0/12 -j ACCEPT

# Drop all other traffic to Elasticsearch port
iptables -A INPUT -p tcp --dport ${ELASTICSEARCH_PORT} -j DROP

# Allow DNS
iptables -A INPUT -p udp --dport 53 -j ACCEPT
iptables -A INPUT -p tcp --dport 53 -j ACCEPT

# Set default policies
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

echo "Firewall rules applied!"
echo "Elasticsearch is now accessible only from Tailscale IP: ${TAILSCALE_IP}"

# Save rules (method varies by distribution)
if command -v netfilter-persistent &> /dev/null; then
    netfilter-persistent save
elif command -v iptables-save &> /dev/null; then
    iptables-save > /etc/iptables/rules.v4 2>/dev/null || \
    iptables-save > /etc/sysconfig/iptables 2>/dev/null || \
    echo "Please manually save iptables rules for your distribution"
fi

echo ""
echo "Current iptables rules:"
iptables -L -n --line-numbers