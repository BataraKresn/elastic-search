#!/bin/bash
# Monitor dpt_data relocation progress

echo "🔄 MONITORING DPT_DATA RELOCATION PROGRESS"
echo "=========================================="

while true; do
    clear
    echo "🔄 MONITORING DPT_DATA RELOCATION - $(date)"
    echo "============================================"
    
    # Shard status
    echo "📊 SHARD STATUS:"
    curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards/dpt_data?v&h=index,shard,prirep,state,node,docs,store&s=index,shard'
    echo ""
    
    # Recovery progress
    echo "⚡ RECOVERY PROGRESS:"
    curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/recovery/dpt_data?v&h=index,shard,time,stage,source_node,target_node,bytes_percent,files_percent&s=index,shard'
    echo ""
    
    # Container sizes
    echo "💾 CONTAINER SIZES:"
    docker ps --size --format "table {{.Names}}\t{{.Size}}" | grep -E "(NAMES|es-coord|es-data01|es-master)"
    echo ""
    
    # Disk usage
    echo "🗄️  DISK USAGE:"
    df -h / | grep -E "(Filesystem|/dev/)"
    echo ""
    
    # Check if relocation complete
    RELOCATING=$(curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards/dpt_data?h=state' | grep RELOCATING | wc -l)
    INITIALIZING=$(curl -s -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards/dpt_data?h=state' | grep INITIALIZING | wc -l)
    
    if [[ $RELOCATING -eq 0 && $INITIALIZING -eq 0 ]]; then
        echo "✅ RELOCATION COMPLETE! All shards STARTED"
        echo "Ready to fix es-coord configuration..."
        break
    else
        echo "⏳ Relocation in progress... ($RELOCATING relocating, $INITIALIZING initializing)"
        echo "Checking again in 2 minutes..."
        sleep 120
    fi
done

echo ""
echo "🎯 NEXT STEP: Run fix-escoord.sh to properly configure coordinator node"