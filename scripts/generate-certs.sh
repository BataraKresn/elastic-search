#!/bin/bash

# Script to generate SSL certificates for Elasticsearch cluster
# This script creates proper SSL certificates for production Elasticsearch deployment

set -e  # Exit on any error

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_DIR="$PROJECT_DIR/config"

echo "🔐 Generating SSL certificates for Elasticsearch cluster..."
echo "📁 Working directory: $PROJECT_DIR"

# Ensure config directory exists
mkdir -p "$CONFIG_DIR"

# Clean up any existing certificates to start fresh
echo "🧹 Cleaning up existing certificates..."
rm -f "$CONFIG_DIR"/*.p12 "$CONFIG_DIR"/*.pem "$CONFIG_DIR"/*.crt "$CONFIG_DIR"/*.key

# Method 1: Use elasticsearch-certutil for proper certificate generation
echo "🚀 Generating CA certificate..."

# Create instances.yml for proper certificate generation
cat > "$CONFIG_DIR/instances.yml" << 'EOF'
instances:
  - name: es-master
    dns:
      - es-master
      - localhost
    ip:
      - 127.0.0.1
      - 100.105.46.41
  - name: es-data01
    dns:
      - es-data01
      - localhost
    ip:
      - 127.0.0.1
      - 100.105.46.41
  - name: es-coord
    dns:
      - es-coord
      - localhost
    ip:
      - 127.0.0.1
      - 100.105.46.41
EOF

echo "📋 Created instances configuration"

# Generate CA certificate
echo "🏗️ Creating Certificate Authority..."
docker run --rm \
    -v "$PROJECT_DIR":/workspace \
    --workdir /workspace \
    --user root \
    docker.elastic.co/elasticsearch/elasticsearch:8.13.4 \
    /usr/share/elasticsearch/bin/elasticsearch-certutil ca \
    --silent \
    --pem \
    --out /workspace/config/ca.zip

# Extract CA files
cd "$CONFIG_DIR"
if [ -f "ca.zip" ]; then
    unzip -o ca.zip
    echo "✅ CA certificate extracted"
else
    echo "❌ Failed to generate CA certificate"
    exit 1
fi

# Generate node certificates using CA
echo "🔑 Generating node certificates..."
docker run --rm \
    -v "$PROJECT_DIR":/workspace \
    --workdir /workspace \
    --user root \
    docker.elastic.co/elasticsearch/elasticsearch:8.13.4 \
    /usr/share/elasticsearch/bin/elasticsearch-certutil cert \
    --silent \
    --pem \
    --ca-cert /workspace/config/ca/ca.crt \
    --ca-key /workspace/config/ca/ca.key \
    --in /workspace/config/instances.yml \
    --out /workspace/config/certificates.zip

# Extract certificates
if [ -f "certificates.zip" ]; then
    unzip -o certificates.zip
    echo "✅ Node certificates extracted"
else
    echo "❌ Failed to generate node certificates"
    exit 1
fi

# Create PKCS12 format certificates for Elasticsearch
echo "📦 Converting certificates to PKCS12 format..."

# Create elastic-certificates.p12 (main certificate bundle with CA)
openssl pkcs12 -export \
    -out elastic-certificates.p12 \
    -inkey es-master/es-master.key \
    -in es-master/es-master.crt \
    -certfile ca/ca.crt \
    -passout pass: \
    -name "elasticsearch" \
    -caname "ca"

# Create truststore with CA certificate
openssl pkcs12 -export \
    -out elastic-truststore.p12 \
    -nokeys \
    -in ca/ca.crt \
    -passout pass: \
    -name "ca"

echo "✅ Certificate and truststore bundles created"

# Set proper ownership and permissions
chmod 644 *.p12 ca/* es-*/*
chown -R $USER:$USER . 2>/dev/null || true

# Clean up temporary files
rm -f ca.zip certificates.zip instances.yml

# Verify certificates
echo "🔍 Verifying certificates..."
if [ -f "elastic-certificates.p12" ]; then
    echo "✅ Main certificate: elastic-certificates.p12 ($(stat -c%s elastic-certificates.p12) bytes)"
fi

if [ -f "elastic-truststore.p12" ]; then
    echo "✅ Truststore: elastic-truststore.p12 ($(stat -c%s elastic-truststore.p12) bytes)"
fi

if [ -f "ca/ca.crt" ]; then
    echo "✅ CA certificate: ca/ca.crt"
    openssl x509 -in ca/ca.crt -noout -subject -dates
fi

if [ -f "es-master/es-master.crt" ]; then
    echo "✅ Master node certificate: es-master/es-master.crt"
    openssl x509 -in es-master/es-master.crt -noout -subject -dates
fi

echo ""
echo "🎉 SSL certificates generated successfully!"
echo "📁 Certificate files created:"
echo "   - config/elastic-certificates.p12 (Main certificate bundle)"
echo "   - config/elastic-truststore.p12 (Truststore with CA)"
echo "   - config/ca/ca.crt (Certificate Authority)"
echo "   - config/es-master/ (Master node certificates)"
echo "   - config/es-data01/ (Data node certificates)"
echo "   - config/es-coord/ (Coordinator node certificates)"
echo ""
echo "✅ Configuration updated:"
echo "   - elasticsearch.yml: SSL enabled"
echo "   - docker-compose.yml: Certificate volumes mounted"
echo ""
echo "📋 Ready to deploy! Next steps:"
echo "   1. 'docker-compose down' (stop current cluster)"
echo "   2. 'docker-compose up -d' (start with SSL enabled)"
echo "   3. Run 'scripts/setup-passwords.sh' to initialize built-in users"
echo ""
echo "🔐 After setup, access via:"
echo "   https://100.105.46.41:9200"
echo "   Username: elastic"
echo "   Password: (from .env file)"