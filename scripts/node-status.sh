#!/bin/bash
# Simple Node Status - seperti output yang diminta user

ES_URL="http://100.105.46.41:9200"

echo "Elasticsearch Cluster Node Status"
echo "=================================="
curl -s "$ES_URL/_cat/nodes?v&h=name,node.role,heap.percent,ram.percent,cpu,load_1m,disk.used_percent"
echo ""
echo "Node Roles:"
echo "  him         = Master node (hot, ingest, master)"
echo "  cw          = Data node (cold, warm)"  
echo "  cdfhilmrstw = Coordinator node (all roles)"
echo ""
echo "Thresholds:"
echo "  heap.percent < 75% (good), < 85% (warning), > 85% (critical)"
echo "  ram.percent  < 80% (good), < 90% (warning), > 90% (critical)"
echo "  disk.used    < 85% (good), < 90% (warning), > 95% (critical)"
