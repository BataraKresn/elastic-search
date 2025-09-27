#!/bin/bash

# 🚨 OBSOLETE SCRIPT - USE new-server-setup.sh INSTEAD
# This script is deprecated and may not work with current configuration
# 
# Use instead: ./new-server-setup.sh

echo "❌ This script is OBSOLETE!"
echo ""
echo "🚀 Use the new setup script instead:"
echo "   ./new-server-setup.sh"
echo ""
echo "Or use the interactive helper:"
echo "   ./es-helper.sh new"
echo ""
exit 1

# OLD SETUP CODE (DEPRECATED):
# Setup script for Elasticsearch production cluster  
# This script will prepare directories and certificates

echo "=== Elasticsearch Production Setup ==="
echo "Setting up Elasticsearch cluster for production..."

# Create data directories with proper permissions (Optimized layout)
echo "Creating optimized data directories..."
sudo mkdir -p /data/esdata-master /data/esdata-data01 /data/esdata-hot01

# Set proper ownership (elasticsearch user in docker has UID 1000)
sudo chown -R 1000:1000 /data/esdata-master /data/esdata-data01 /data/esdata-hot01

# Set proper permissions
sudo chmod -R 755 /data/esdata-master /data/esdata-data01 /data/esdata-hot01

echo "Data directories created and configured:"
echo "  Master: /data/esdata-master"
echo "  Data: /data/esdata-data01"  
echo "  Hot: /data/esdata-hot01"

# Fix any permission issues from previous runs
echo "Ensuring proper permissions for Elasticsearch..."
sudo chown -R 1000:1000 /data/esdata-* 2>/dev/null || true
sudo chmod -R 755 /data/esdata-* 2>/dev/null || true

# Generate SSL certificates
echo "Generating SSL certificates..."
chmod +x scripts/generate-certs.sh
./scripts/generate-certs.sh

# Set vm.max_map_count for Elasticsearch
echo "Setting vm.max_map_count for Elasticsearch..."
sudo sysctl -w vm.max_map_count=262144
echo 'vm.max_map_count=262144' | sudo tee -a /etc/sysctl.conf

# Make setup-passwords.sh executable
chmod +x scripts/setup-passwords.sh

echo ""
echo "=== Setup Complete - Memory Optimized ==="
echo "Your Elasticsearch cluster is ready to start!"
echo ""
echo "To start the cluster:"
echo "  docker compose up -d"
echo ""
echo "To check cluster health:"
echo "  curl -u elastic:\$ELASTIC_PASSWORD http://100.105.46.41:9200/_cluster/health"
echo ""
echo "Access Information:"
echo "  URL: http://100.105.46.41:9200 (Tailscale only)"
echo "  Username: elastic"
echo "  Password: (check .env file)"
echo ""
echo "Memory optimizations applied (16GB from 32GB available):"
echo "  - Total JVM heap: ~12GB (es-master: 4GB, es-data01: 6GB, es-coord: 2GB)"
echo "  - Master node: 4GB heap (master + hot data)"
echo "  - Data node: 6GB heap (warm/cold data)"
echo "  - Coordinating node: 2GB heap (query coordination)"
echo "  - Bootstrap memory lock enabled"
echo "  - 3-node simplified cluster architecture"
echo ""
echo "Production optimizations applied:"
echo "  - Memory: 16GB from 32GB available RAM (heap + OS cache)"
echo "  - CPU: 12 Core thread pool configuration (write:12, search:24)"
echo "  - Storage: Split between /data and / partitions (800GB+ capacity)"
echo "  - Security: SSL transport + authentication enabled"
echo "  - Architecture: 3-node cluster (master+hot, data, coordinator)"
echo "  - Access: Tailscale only (100.105.46.41)"
echo ""