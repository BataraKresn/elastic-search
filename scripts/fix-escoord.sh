#!/bin/bash
# Fix es-coord container after relocation complete

echo "=== FIXING ES-COORD CONFIGURATION ==="

echo "1. Checking current shard status..."
curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards/dpt_data?v&h=index,shard,prirep,state,node&s=index,shard'
echo ""

echo "2. Stopping es-coord container..."
cd /data/elastic-search
docker-compose stop es-coord

echo "3. Backing up container data (just in case)..."
docker commit es-coord es-coord-backup-$(date +%Y%m%d-%H%M%S)

echo "4. Removing old container..."
docker-compose rm -f es-coord

echo "5. Starting es-coord with proper configuration..."
docker-compose up -d es-coord

echo "6. Checking new container status..."
sleep 30
docker ps --size | grep es-coord
echo ""

echo "7. Verifying node roles..."
curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes?v&h=name,node.role,heap.percent,ram.percent,disk.used_percent&s=name'

echo ""
echo "✅ ES-COORD CONFIGURATION FIXED!"