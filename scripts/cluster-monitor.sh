#!/bin/bash
# Elasticsearch Cluster Monitoring Script

ES_URL="http://100.105.46.41:9200"
DATE=$(date '+%Y-%m-%d %H:%M:%S')

echo "=========================================="
echo "Elasticsearch Cluster Monitor - $DATE"
echo "=========================================="

# 1. Cluster Health
echo -e "\n🏥 CLUSTER HEALTH:"
curl -s $ES_URL/_cluster/health | jq -r '
  "Status: \(.status) | Nodes: \(.number_of_nodes) | Data Nodes: \(.number_of_data_nodes)",
  "Active Shards: \(.active_shards) | Unassigned: \(.unassigned_shards)"'

# 2. Node Overview (seperti output user)  
echo -e "\n📊 NODE OVERVIEW:"
curl -s "$ES_URL/_cat/nodes?h=name,node.role,heap.percent,ram.percent,cpu,load_1m,disk.used_percent&format=json" | \
jq -r '["name", "role", "heap.percent", "ram.percent", "cpu", "load_1m", "disk.used_percent"], 
       (.[] | [.name, .["node.role"], .["heap.percent"], .["ram.percent"], .cpu, .["load_1m"], .["disk.used_percent"]]) | 
       @tsv' | column -t

# 3. Memory Usage
echo -e "\n💾 MEMORY USAGE:"
docker stats --no-stream --format "table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}" | grep es-

# 4. Index Statistics
echo -e "\n📁 TOP INDICES BY SIZE:"
curl -s "$ES_URL/_cat/indices?h=index,health,docs.count,store.size&s=store.size:desc&format=json" | \
head -n 10 | jq -r '["INDEX", "HEALTH", "DOCS", "SIZE"], 
                    (.[] | [.index, .health, .["docs.count"], .["store.size"]]) | @tsv' | column -t

# 5. Performance Metrics
echo -e "\n⚡ PERFORMANCE METRICS:"
curl -s "$ES_URL/_nodes/stats/indices/search,indices/indexing" | \
jq -r '.nodes | to_entries[] | 
  "Node: \(.value.name)",
  "  Search: \(.value.indices.search.query_total) queries (\(.value.indices.search.query_time_in_millis)ms total)",
  "  Indexing: \(.value.indices.indexing.index_total) docs (\(.value.indices.indexing.index_time_in_millis)ms total)",
  ""'

# 6. Alerts Check
echo -e "\n🚨 HEALTH ALERTS:"
ALERTS=0

# Check heap usage > 75%
curl -s "$ES_URL/_cat/nodes?h=name,heap.percent&format=json" | \
jq -r '.[] | select(.["heap.percent"] | tonumber > 75) | "⚠️  HIGH HEAP: \(.name) at \(.["heap.percent"])%"'

# Check disk usage > 85%  
curl -s "$ES_URL/_cat/nodes?h=name,disk.used_percent&format=json" | \
jq -r '.[] | select(.["disk.used_percent"] | tonumber > 85) | "⚠️  HIGH DISK: \(.name) at \(.["disk.used_percent"])%"'

# Check cluster health
HEALTH=$(curl -s $ES_URL/_cluster/health | jq -r '.status')
if [ "$HEALTH" != "green" ]; then
    echo "⚠️  CLUSTER STATUS: $HEALTH"
    ALERTS=1
fi

if [ $ALERTS -eq 0 ]; then
    echo "✅ All systems normal"
fi

echo -e "\n=========================================="
