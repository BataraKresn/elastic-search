#!/bin/bash

# Elasticsearch Cluster Optimization Script
# Optimize memory usage and data distribution

# Configuration
TARGET_HOST="100.105.46.41:9200"
TARGET_USER="elastic"
TARGET_PASS="K4a8ep8sMJMu4YxD"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Function to make authenticated curl requests to ES
curl_es() {
    local method=$1
    local endpoint=$2
    local data=$3
    
    if [ -n "$data" ]; then
        curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X "$method" "http://${TARGET_HOST}${endpoint}" \
             -H "Content-Type: application/json" \
             -d "$data"
    else
        curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X "$method" "http://${TARGET_HOST}${endpoint}"
    fi
}

echo -e "${BLUE}🔧 Elasticsearch Cluster Optimization${NC}"
echo -e "${BLUE}=====================================${NC}"
echo ""

# 1. Set recovery throttling to reduce memory pressure (safe during active restore)
echo -e "${CYAN}📊 Setting Recovery Throttling (Active Restore Safe)...${NC}"
curl_es "PUT" "/_cluster/settings" '{
  "persistent": {
    "indices.recovery.max_bytes_per_sec": "150mb",
    "cluster.routing.allocation.node_concurrent_recoveries": 1,
    "cluster.routing.allocation.node_initial_primaries_recoveries": 2,
    "cluster.routing.allocation.cluster_concurrent_rebalance": 1
  }
}'
echo -e "${GREEN}✅ Recovery throttling applied${NC}"
echo ""

# 2. Configure data distribution for balanced storage
echo -e "${CYAN}📊 Setting Data Distribution Policy...${NC}"
curl_es "PUT" "/_cluster/settings" '{
  "persistent": {
    "cluster.routing.allocation.balance.shard": 0.55,
    "cluster.routing.allocation.balance.index": 0.45,
    "cluster.routing.allocation.balance.disk_usage": 2.0,
    "cluster.routing.allocation.disk.watermark.low": "80%",
    "cluster.routing.allocation.disk.watermark.high": "90%",
    "cluster.routing.allocation.disk.watermark.flood_stage": "95%"
  }
}'
echo -e "${GREEN}✅ Data distribution policy set${NC}"
echo ""

# 3. Set index template for automatic sharding of new indices
echo -e "${CYAN}📊 Creating Index Template for Auto-Sharding...${NC}"
curl_es "PUT" "/_index_template/auto-shard-template" '{
  "index_patterns": ["*"],
  "priority": 100,
  "template": {
    "settings": {
      "number_of_shards": 2,
      "number_of_replicas": 0,
      "routing.allocation.total_shards_per_node": 1,
      "refresh_interval": "30s",
      "index.merge.policy.max_merged_segment": "5gb"
    }
  }
}'
echo -e "${GREEN}✅ Auto-sharding template created${NC}"
echo ""

# 4. Configure memory circuit breakers
echo -e "${CYAN}📊 Configuring Memory Circuit Breakers...${NC}"
curl_es "PUT" "/_cluster/settings" '{
  "persistent": {
    "indices.breaker.total.limit": "70%",
    "indices.breaker.fielddata.limit": "30%",
    "indices.breaker.request.limit": "40%"
  }
}'
echo -e "${GREEN}✅ Circuit breakers configured${NC}"
echo ""

# 5. Show current allocation
echo -e "${CYAN}📊 Current Cluster Status:${NC}"
echo ""
echo -e "${YELLOW}Nodes:${NC}"
curl_es "GET" "/_cat/nodes?v&h=name,node.role,heap.percent,ram.percent,disk.used_percent"
echo ""
echo -e "${YELLOW}Allocation:${NC}"
curl_es "GET" "/_cat/allocation?v&h=node,shards,disk.indices,disk.used,disk.avail,disk.percent"
echo ""

echo -e "${GREEN}🎉 Cluster optimization completed!${NC}"
echo ""
echo -e "${BLUE}Benefits:${NC}"
echo -e "  • 🔄 Recovery throttled to reduce memory usage"
echo -e "  • 📊 Balanced data distribution between nodes"
echo -e "  • 🎯 New indices automatically use 2 shards (1 per data node)"
echo -e "  • 🛡️ Memory circuit breakers prevent OOM"
echo -e "  • 💾 Disk watermarks prevent storage issues"