#!/bin/bash

# Daily Health Check Script
# Run this daily to monitor Elasticsearch cluster health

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

# Function to make authenticated curl requests
curl_es() {
    local method=$1
    local endpoint=$2
    curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X "$method" "http://${TARGET_HOST}${endpoint}"
}

echo -e "${BLUE}🏥 Elasticsearch Daily Health Check${NC}"
echo -e "${BLUE}===================================${NC}"
echo -e "${CYAN}Date: $(date)${NC}"
echo ""

# 1. Cluster Health
echo -e "${CYAN}📊 Cluster Health:${NC}"
HEALTH=$(curl_es "GET" "/_cluster/health")
STATUS=$(echo "$HEALTH" | jq -r '.status')
NODES=$(echo "$HEALTH" | jq -r '.number_of_nodes')
SHARDS=$(echo "$HEALTH" | jq -r '.active_shards_percent_as_number')

case $STATUS in
    "green")
        echo -e "   Status: ${GREEN}✅ $STATUS${NC}"
        ;;
    "yellow")
        echo -e "   Status: ${YELLOW}⚠️  $STATUS${NC}"
        ;;
    "red")
        echo -e "   Status: ${RED}❌ $STATUS${NC}"
        ;;
esac

echo -e "   Nodes: $NODES"
echo -e "   Shards: $SHARDS%"
echo ""

# 2. Memory Usage
echo -e "${CYAN}💾 Memory Usage:${NC}"
NODES_STATS=$(curl_es "GET" "/_nodes/stats/jvm")
echo "$NODES_STATS" | jq -r '.nodes[] | "   \(.name): \(.jvm.mem.heap_used_percent)% heap used"'
echo ""

# 3. Disk Usage  
echo -e "${CYAN}💿 Disk Usage:${NC}"
DISK_STATS=$(curl_es "GET" "/_nodes/stats/fs")
echo "$DISK_STATS" | jq -r '.nodes[] | "   \(.name): \((.fs.total.available_in_bytes / .fs.total.total_in_bytes * 100) | floor)% available"'
echo ""

# 4. Index Count
echo -e "${CYAN}📋 Indices:${NC}"
INDEX_COUNT=$(curl_es "GET" "/_cat/indices" | wc -l)
echo -e "   Total Indices: $INDEX_COUNT"
echo ""

# 5. Recent Snapshots
echo -e "${CYAN}📦 Recent Backups:${NC}"
SNAPSHOTS=$(curl_es "GET" "/_snapshot/elastic-master/_all")
SNAPSHOT_COUNT=$(echo "$SNAPSHOTS" | jq '.snapshots | length')
if [ "$SNAPSHOT_COUNT" -gt 0 ]; then
    LATEST=$(echo "$SNAPSHOTS" | jq -r '.snapshots[-1] | "\(.snapshot): \(.state) (\(.end_time // "in progress"))"')
    echo -e "   Latest: $LATEST"
    echo -e "   Total Snapshots: $SNAPSHOT_COUNT"
else
    echo -e "   ${YELLOW}⚠️  No snapshots found${NC}"
fi
echo ""

# 6. ILM Status
echo -e "${CYAN}🔄 ILM Policies:${NC}"
ILM_POLICIES=$(curl_es "GET" "/_ilm/policy")
POLICY_COUNT=$(echo "$ILM_POLICIES" | jq 'keys | length')
echo -e "   Active Policies: $POLICY_COUNT"
echo ""

# 7. Next Backup Schedule
echo -e "${CYAN}📅 Next Scheduled Backup:${NC}"
SLM_POLICIES=$(curl_es "GET" "/_slm/policy/monthly-backup")
NEXT_MILLIS=$(echo "$SLM_POLICIES" | jq -r '.["monthly-backup"].next_execution_millis // 0')
if [ "$NEXT_MILLIS" -gt 0 ]; then
    NEXT_BACKUP=$(date -d "@$(($NEXT_MILLIS / 1000))" '+%Y-%m-%d %H:%M:%S')
    echo -e "   Monthly Backup: $NEXT_BACKUP"
else
    echo -e "   ${YELLOW}⚠️  Monthly backup not scheduled${NC}"
fi
echo ""

# 8. System Resources (if available)
echo -e "${CYAN}🖥️  System Resources:${NC}"
if command -v free &> /dev/null; then
    MEMORY_USAGE=$(free | awk 'NR==2{printf "%.1f%%", $3*100/$2}')
    echo -e "   System Memory: $MEMORY_USAGE used"
fi

if command -v df &> /dev/null; then
    ROOT_USAGE=$(df / | awk 'NR==2{print $5}')
    DATA_USAGE=$(df /data | awk 'NR==2{print $5}')
    echo -e "   Disk Usage (/) : $ROOT_USAGE used"
    echo -e "   Disk Usage (/data): $DATA_USAGE used"
fi
echo ""

# Summary  
echo -e "${BLUE}📈 Health Summary:${NC}"
if [ "$STATUS" = "green" ] && [ "${SHARDS%.*}" = "100" ] && [ "$SNAPSHOT_COUNT" -gt 0 ]; then
    echo -e "   ${GREEN}✅ Cluster is healthy and ready${NC}"
elif [ "$STATUS" = "green" ] && [ "${SHARDS%.*}" = "100" ] && [ "$SNAPSHOT_COUNT" -eq 0 ]; then
    echo -e "   ${YELLOW}⚠️  Cluster healthy but no backups found${NC}"
elif [ "$STATUS" = "yellow" ]; then
    echo -e "   ${YELLOW}⚠️  Cluster needs attention${NC}"
else
    echo -e "   ${RED}❌ Cluster has issues - investigate immediately${NC}"
fi

echo ""
echo -e "${CYAN}💡 Commands to run if issues found:${NC}"
echo -e "   ./scripts/node-status.sh     - Detailed node status"  
echo -e "   ./scripts/monitor.sh         - Resource monitoring"
echo -e "   docker logs es-master        - Check master logs"
echo -e "   docker logs es-data01        - Check data node logs"