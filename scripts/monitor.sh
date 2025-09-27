#!/bin/bash

# Monitoring script untuk Elasticsearch production cluster
source .env

BASE_URL="http://100.105.46.41:9200"
AUTH="elastic:${ELASTIC_PASSWORD}"

echo "=== Elasticsearch Cluster Monitoring ==="
echo "Timestamp: $(date)"
echo ""

# Cluster Health
echo "1. CLUSTER HEALTH"
echo "=================="
curl -s -u "${AUTH}" "${BASE_URL}/_cluster/health?pretty" | jq '
{
  "status": .status,
  "number_of_nodes": .number_of_nodes,
  "active_primary_shards": .active_primary_shards,
  "active_shards": .active_shards,
  "relocating_shards": .relocating_shards,
  "initializing_shards": .initializing_shards,
  "unassigned_shards": .unassigned_shards
}'

echo ""
echo "2. NODE INFORMATION" 
echo "==================="
curl -s -u "${AUTH}" "${BASE_URL}/_cat/nodes?v&h=name,role,heap.percent,ram.percent,cpu,load_1m,disk.used_percent,master"

echo ""
echo "3. INDEX STATISTICS"
echo "==================="
curl -s -u "${AUTH}" "${BASE_URL}/_cat/indices?v&h=index,health,status,pri,rep,docs.count,store.size,pri.store.size&s=store.size:desc" | head -20

echo ""
echo "4. CLUSTER DISK USAGE"
echo "===================="
curl -s -u "${AUTH}" "${BASE_URL}/_cat/allocation?v&h=node,disk.indices,disk.used,disk.avail,disk.total,disk.percent"

echo ""
echo "5. SHARD ALLOCATION"
echo "=================="
curl -s -u "${AUTH}" "${BASE_URL}/_cat/shards?v&h=index,shard,prirep,state,docs,store,node&s=store:desc" | head -15

echo ""
echo "6. PENDING TASKS"
echo "================"
PENDING=$(curl -s -u "${AUTH}" "${BASE_URL}/_cat/pending_tasks?v")
if [ -z "$PENDING" ]; then
    echo "No pending tasks"
else
    echo "$PENDING"
fi

echo ""
echo "7. MEMORY USAGE"
echo "==============="
curl -s -u "${AUTH}" "${BASE_URL}/_nodes/stats/jvm?pretty" | jq '.nodes[] | {
  name: .name,
  heap_used_percent: .jvm.mem.heap_used_percent,
  heap_max: .jvm.mem.heap_max_in_bytes,
  heap_used: .jvm.mem.heap_used_in_bytes
}'

echo ""
echo "8. THREAD POOL STATUS"
echo "===================="
curl -s -u "${AUTH}" "${BASE_URL}/_cat/thread_pool/search,write,get?v&h=node_name,name,active,queue,rejected,completed"