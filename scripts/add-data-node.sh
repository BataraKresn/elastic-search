#!/bin/bash

# Add New Data Node to Elasticsearch Cluster
# Usage: ./add-data-node.sh NODE_NAME [STORAGE_PATH]

set -e

NODE_NAME=$1
STORAGE_PATH=${2:-"/var/lib/elasticsearch/esdata-$NODE_NAME"}

if [ -z "$NODE_NAME" ]; then
    echo "Usage: $0 NODE_NAME [STORAGE_PATH]"
    echo "Example: $0 es-data02"
    echo "Example: $0 es-data03 /data/esdata-data03"
    exit 1
fi

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}   Elasticsearch Add Data Node Tool   ${NC}"
echo -e "${CYAN}========================================${NC}"
echo ""
echo "Node Name: $NODE_NAME"
echo "Storage Path: $STORAGE_PATH"
echo ""

# Check if cluster is accessible
echo -e "${BLUE}=== Checking Cluster Health ===${NC}"
CLUSTER_HEALTH=$(curl -s -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cluster/health || echo "")

if [ -z "$CLUSTER_HEALTH" ]; then
    echo -e "${RED}❌ Cannot access Elasticsearch cluster${NC}"
    echo "Please ensure cluster is running and accessible"
    exit 1
fi

CLUSTER_STATUS=$(echo $CLUSTER_HEALTH | jq -r '.status // "unknown"')
echo -e "Cluster Status: ${GREEN}$CLUSTER_STATUS${NC}"

if [ "$CLUSTER_STATUS" = "red" ]; then
    echo -e "${RED}⚠️  Cluster is in RED status. Adding node may cause issues.${NC}"
    read -p "Continue anyway? (y/N): " -r continue_red
    if [[ ! $continue_red =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 1
    fi
fi

# Step 1: Generate SSL Certificates
echo ""
echo -e "${BLUE}=== Step 1: Generating SSL Certificates ===${NC}"
if [ -f "/data/elastic-search/config/$NODE_NAME/$NODE_NAME.crt" ]; then
    echo -e "${YELLOW}⚠️  Certificate already exists for $NODE_NAME${NC}"
    read -p "Regenerate certificate? (y/N): " -r regen_cert
    if [[ $regen_cert =~ ^[Yy]$ ]]; then
        ./scripts/generate-node-cert.sh "$NODE_NAME"
    else
        echo "Using existing certificate"
    fi
else
    ./scripts/generate-node-cert.sh "$NODE_NAME"
fi

# Step 2: Create Data Directory
echo ""
echo -e "${BLUE}=== Step 2: Creating Data Directory ===${NC}"
if [ -d "$STORAGE_PATH" ]; then
    echo -e "${YELLOW}⚠️  Directory already exists: $STORAGE_PATH${NC}"
    echo "Checking permissions..."
else
    echo "Creating directory: $STORAGE_PATH"
    mkdir -p "$STORAGE_PATH"
fi

echo "Setting permissions..."
chmod 700 "$STORAGE_PATH"
chown 1000:1000 "$STORAGE_PATH"
echo -e "${GREEN}✅ Directory ready: $STORAGE_PATH${NC}"

# Display disk space
AVAILABLE_SPACE=$(df -h "$STORAGE_PATH" | tail -1 | awk '{print $4}')
echo "Available space: $AVAILABLE_SPACE"

# Step 3: Check Docker Compose Configuration
echo ""
echo -e "${BLUE}=== Step 3: Checking Docker Compose Configuration ===${NC}"
if grep -q "$NODE_NAME:" docker-compose.yml; then
    echo -e "${GREEN}✅ Node configuration found in docker-compose.yml${NC}"
else
    echo -e "${RED}❌ Node configuration not found in docker-compose.yml${NC}"
    echo ""
    echo -e "${YELLOW}Please add the following to your docker-compose.yml:${NC}"
    echo ""
    cat << EOF
  $NODE_NAME:
    image: docker.elastic.co/elasticsearch/elasticsearch:8.13.4
    container_name: $NODE_NAME
    restart: always
    env_file:
      - .env
    environment:
      - node.name=$NODE_NAME
      - node.roles=data
      - ES_JAVA_OPTS=\${ES_JAVA_OPTS_DATA}
      - bootstrap.memory_lock=true
      - ELASTIC_PASSWORD=\${ELASTIC_PASSWORD}
    ulimits:
      memlock:
        soft: -1
        hard: -1
      nofile:
        soft: 65536
        hard: 65536
    volumes:
      - $STORAGE_PATH:/usr/share/elasticsearch/data
      - ./config/elasticsearch-data.yml:/usr/share/elasticsearch/config/elasticsearch.yml:ro
      - ./config/ca:/usr/share/elasticsearch/config/ca:ro
      - ./config/$NODE_NAME:/usr/share/elasticsearch/config/$NODE_NAME:ro
      - /etc/localtime:/etc/localtime:ro
      - /etc/timezone:/etc/timezone:ro
    networks:
      - elastic
EOF
    echo ""
    read -p "Configuration added manually? (y/N): " -r config_added
    if [[ ! $config_added =~ ^[Yy]$ ]]; then
        echo "Please add the configuration and run this script again"
        exit 1
    fi
fi

# Step 4: Start Node
echo ""
echo -e "${BLUE}=== Step 4: Starting Node ===${NC}"
echo "Starting $NODE_NAME..."

# Check if container already exists
if docker ps -a --format "table {{.Names}}" | grep -q "^$NODE_NAME$"; then
    echo -e "${YELLOW}Container $NODE_NAME already exists${NC}"
    read -p "Restart container? (y/N): " -r restart_container
    if [[ $restart_container =~ ^[Yy]$ ]]; then
        docker-compose restart "$NODE_NAME"
    fi
else
    docker-compose up -d "$NODE_NAME"
fi

# Wait for node to be ready
echo ""
echo -e "${BLUE}=== Step 5: Waiting for Node to Join Cluster ===${NC}"
echo "Waiting for $NODE_NAME to join cluster..."

for i in {1..60}; do
    sleep 5
    NODES_COUNT=$(curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes' | wc -l)
    NODE_FOUND=$(curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes' | grep -c "$NODE_NAME" || echo 0)
    
    echo "Attempt $i/60: Found $NODES_COUNT nodes, looking for $NODE_NAME..."
    
    if [ "$NODE_FOUND" -gt 0 ]; then
        echo -e "${GREEN}✅ Node $NODE_NAME joined cluster!${NC}"
        break
    fi
    
    if [ $i -eq 60 ]; then
        echo -e "${RED}❌ Timeout waiting for node to join cluster${NC}"
        echo "Check logs: docker logs $NODE_NAME"
        exit 1
    fi
done

# Step 6: Verify Node Status
echo ""
echo -e "${BLUE}=== Step 6: Verifying Node Status ===${NC}"

# Show all nodes
echo -e "${GREEN}All cluster nodes:${NC}"
curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes?v'

echo ""

# Show cluster health
echo -e "${GREEN}Cluster health:${NC}"
curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cluster/health?pretty'

echo ""

# Show shard allocation
echo -e "${GREEN}Shard allocation:${NC}"
curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/allocation?v'

echo ""
echo -e "${GREEN}=== Node Addition Complete! ===${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "1. Monitor shard rebalancing: curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/recovery?v&active_only'"
echo "2. Check data distribution: curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards?v' | grep $NODE_NAME"
echo "3. Monitor disk usage: du -sh $STORAGE_PATH"
echo "4. Use allocation filtering to direct specific indices to this node if needed"
echo ""
echo -e "${GREEN}Node $NODE_NAME is ready for production! 🎉${NC}"