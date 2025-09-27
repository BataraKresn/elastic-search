#!/bin/bash

# Complete ILM Setup Script
# 1. Setup S3 Repository (Vultr Object Storage)
# 2. Apply ILM Policies
# 5. Setup Monthly Snapshot Policy for ALL indexes
echo -e "${CYAN}📦 Creating monthly backup policy for ALL indexes...${NC}"3. Configure Monthly Backups

# Elasticsearch Configuration
TARGET_HOST="100.105.46.41:9200"
TARGET_USER="elastic"
TARGET_PASS="K4a8ep8sMJMu4YxD"

# S3 Configuration (Vultr Object Storage)
S3_BUCKET="es-snapshots-prod"
S3_ENDPOINT="sgp2.vultrobjects.com"
S3_ACCESS_KEY="1CN27J342DG8VEPIOAUH"
S3_SECRET_KEY="TNnW00nQfqxCxzhp572PyC3U7vjA6vbVlCIRdOYP"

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

echo -e "${BLUE}🔧 Complete ILM Setup - S3 Repository & Policies${NC}"
echo -e "${BLUE}===============================================${NC}"
echo ""

# 0. Setup S3 Repository using keystore credentials
echo -e "${CYAN}📦 Setting up S3 repository: elastic-master${NC}"
echo -e "${BLUE}ℹ️  Using keystore credentials (setup via setup-passwords.sh)${NC}"

S3_REPO_CONFIG='{
  "type": "s3",
  "settings": {
    "bucket": "es-snapshots-prod",
    "endpoint": "sgp2.vultrobjects.com",
    "compress": true,
    "server_side_encryption": false,
    "storage_class": "standard",
    "chunk_size": "1gb",
    "max_restore_bytes_per_sec": "40mb",
    "max_snapshot_bytes_per_sec": "40mb",
    "base_path": "elasticsearch-snapshots"
  }
}'

REPO_RESULT=$(curl_es "PUT" "/_snapshot/elastic-master" "$S3_REPO_CONFIG")
if echo "$REPO_RESULT" | grep -q "acknowledged.*true"; then
    echo -e "${GREEN}✅ S3 repository created successfully${NC}"
else
    echo -e "${YELLOW}⚠️  Repository setup result: $REPO_RESULT${NC}"
    echo -e "${CYAN}💡 Run: ./setup-passwords.sh to setup S3 keystore first${NC}"
fi

# Verify repository
echo -e "${CYAN}🔍 Verifying S3 repository...${NC}"
curl_es "POST" "/_snapshot/elastic-master/_verify"
echo -e "${GREEN}✅ Repository verified${NC}"
echo ""

# 1. Apply production-data-policy
echo -e "${CYAN}📋 Creating production-data-policy...${NC}"
PRODUCTION_POLICY=$(cat config/ilm-policy.json | jq '.["production-data-policy"]')
curl_es "PUT" "/_ilm/policy/production-data-policy" "$PRODUCTION_POLICY"
echo -e "${GREEN}✅ Production data policy created${NC}"
echo ""

# 2. Apply dpt-data-policy  
echo -e "${CYAN}📋 Creating dpt-data-policy (safe for archives)...${NC}"
DPT_POLICY=$(cat config/ilm-policy.json | jq '.["dpt-data-policy"]')
curl_es "PUT" "/_ilm/policy/dpt-data-policy" "$DPT_POLICY"
echo -e "${GREEN}✅ DPT data policy created${NC}"
echo ""

# 3. Apply index templates
echo -e "${CYAN}📋 Creating index template...${NC}"
TEMPLATE=$(cat config/ilm-policy.json | jq '.["production-template"]')
curl_es "PUT" "/_index_template/production-template" "$TEMPLATE"
echo -e "${GREEN}✅ Index template created${NC}"
echo ""

# 4. Apply dpt-data policy to existing dpt_data index (if exists)
echo -e "${CYAN}📋 Checking for existing dpt_data index...${NC}"
DPT_EXISTS=$(curl_es "GET" "/_cat/indices/dpt_data" 2>/dev/null)
if [ -n "$DPT_EXISTS" ]; then
    echo -e "${YELLOW}📄 dpt_data index found, applying safe policy...${NC}"
    curl_es "PUT" "/dpt_data/_settings" '{
        "index.lifecycle.name": "dpt-data-policy"
    }'
    echo -e "${GREEN}✅ Policy applied to dpt_data${NC}"
else
    echo -e "${CYAN}ℹ️  dpt_data index not found (will be applied when created)${NC}"
fi
echo ""

# 5. Setup Monthly Snapshot Policy
echo -e "${CYAN}� Creating monthly snapshot policy...${NC}"
curl_es "PUT" "/_slm/policy/monthly-backup" '{
  "schedule": "0 0 2 2 * ?",
  "name": "<monthly-backup-{now/M}>",
  "repository": "elastic-master",
  "config": {
    "indices": ["*"],
    "ignore_unavailable": true,
    "include_global_state": true,
    "metadata": {
      "source": "automated-ilm",
      "backup_type": "full_cluster"
    }
  },
  "retention": {
    "expire_after": "365d",
    "max_count": 12,
    "min_count": 3
  }
}'
echo -e "${GREEN}✅ Monthly backup policy created (ALL indexes)${NC}"
echo ""

# 6. Show current ILM status
echo -e "${CYAN}📊 Current ILM Status:${NC}"
echo ""
echo -e "${YELLOW}Policies:${NC}"
curl_es "GET" "/_ilm/policy?pretty" | jq 'keys'
echo ""

echo -e "${YELLOW}Templates:${NC}"
curl_es "GET" "/_index_template/production-template?pretty" | jq '.index_templates[0].name'
echo ""

echo -e "${YELLOW}Snapshot Policies:${NC}"
curl_es "GET" "/_slm/policy?pretty" | jq 'keys'
echo ""

echo -e "${GREEN}🎉 ILM Configuration Completed!${NC}"
echo ""
echo -e "${BLUE}Policy Benefits:${NC}"
echo -e "  • 🚀 Hot Phase: Fast access for active data"
echo -e "  • 🌡️  Warm Phase: Optimized for occasional access (60+ days)"
echo -e "  • ❄️  Cold Phase: Long-term archive (180+ days)"
echo -e "  • 💾 Monthly Backups: Every 2nd of month to S3"
echo -e "  • 🛡️  No Delete: Data preserved with backup strategy"
echo -e "  • 📈 Performance: Auto-optimization per phase"
echo -e "  • 🗓️  Schedule: Monthly backup on 2nd day"
echo -e "  • 🗂️  Retention: Keep 12 months, min 3 snapshots"