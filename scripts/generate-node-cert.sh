#!/bin/bash

# Generate SSL Certificate for Elasticsearch Node
# Usage: ./generate-node-cert.sh NODE_NAME

set -e

NODE_NAME=$1
if [ -z "$NODE_NAME" ]; then
    echo "Usage: $0 NODE_NAME"
    echo "Example: $0 es-data02"
    exit 1
fi

# Configuration
CONFIG_DIR="/data/elastic-search/config"
NODE_DIR="$CONFIG_DIR/$NODE_NAME"
CA_CERT="$CONFIG_DIR/ca/ca.crt"
CA_KEY="$CONFIG_DIR/ca/ca.key"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== Elasticsearch Node Certificate Generator ===${NC}"
echo "Node Name: $NODE_NAME"
echo "Config Directory: $NODE_DIR"
echo ""

# Check if CA exists
if [ ! -f "$CA_CERT" ] || [ ! -f "$CA_KEY" ]; then
    echo -e "${RED}❌ CA certificate or key not found!${NC}"
    echo "CA Cert: $CA_CERT"
    echo "CA Key: $CA_KEY"
    exit 1
fi

# Create node directory
echo -e "${BLUE}Creating node directory...${NC}"
mkdir -p "$NODE_DIR"

# Generate private key
echo -e "${BLUE}Generating private key...${NC}"
openssl genrsa -out "$NODE_DIR/$NODE_NAME.key" 2048
if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ Private key generated: $NODE_DIR/$NODE_NAME.key${NC}"
else
    echo -e "${RED}❌ Failed to generate private key${NC}"
    exit 1
fi

# Create certificate signing request
echo -e "${BLUE}Creating certificate signing request...${NC}"
openssl req -new \
    -key "$NODE_DIR/$NODE_NAME.key" \
    -out "$NODE_DIR/$NODE_NAME.csr" \
    -subj "/CN=$NODE_NAME"

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ CSR created: $NODE_DIR/$NODE_NAME.csr${NC}"
else
    echo -e "${RED}❌ Failed to create CSR${NC}"
    exit 1
fi

# Sign certificate with CA
echo -e "${BLUE}Signing certificate with CA...${NC}"
openssl x509 -req \
    -in "$NODE_DIR/$NODE_NAME.csr" \
    -CA "$CA_CERT" \
    -CAkey "$CA_KEY" \
    -out "$NODE_DIR/$NODE_NAME.crt" \
    -days 365 \
    -CAcreateserial

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✅ Certificate signed: $NODE_DIR/$NODE_NAME.crt${NC}"
else
    echo -e "${RED}❌ Failed to sign certificate${NC}"
    exit 1
fi

# Set proper permissions
chmod 644 "$NODE_DIR/$NODE_NAME.crt"
chmod 600 "$NODE_DIR/$NODE_NAME.key"
chmod 644 "$NODE_DIR/$NODE_NAME.csr"

# Verify certificate
echo -e "${BLUE}Verifying certificate...${NC}"
CERT_SUBJECT=$(openssl x509 -in "$NODE_DIR/$NODE_NAME.crt" -text -noout | grep "Subject:" | sed 's/.*CN = //')

if [ "$CERT_SUBJECT" = "$NODE_NAME" ]; then
    echo -e "${GREEN}✅ Certificate verification passed${NC}"
    echo "Subject: $CERT_SUBJECT"
else
    echo -e "${RED}❌ Certificate verification failed${NC}"
    echo "Expected: $NODE_NAME"
    echo "Got: $CERT_SUBJECT"
    exit 1
fi

# Display certificate info
echo ""
echo -e "${GREEN}=== Certificate Generation Complete ===${NC}"
echo "Node: $NODE_NAME"
echo "Files created:"
echo "  - Private Key: $NODE_DIR/$NODE_NAME.key (600)"
echo "  - Certificate: $NODE_DIR/$NODE_NAME.crt (644)"  
echo "  - CSR: $NODE_DIR/$NODE_NAME.csr (644)"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "1. Add node configuration to docker-compose.yml"
echo "2. Create data directory: mkdir -p /var/lib/elasticsearch/esdata-$NODE_NAME"
echo "3. Set permissions: chmod 700 /var/lib/elasticsearch/esdata-$NODE_NAME && chown 1000:1000 /var/lib/elasticsearch/esdata-$NODE_NAME"
echo "4. Start node: docker-compose up -d $NODE_NAME"
echo ""
echo -e "${GREEN}Certificate ready for use! 🎉${NC}"