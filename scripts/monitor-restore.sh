#!/bin/bash

# Elasticsearch Restore Monitoring Script
# Monitor active restore operations in real-time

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
NC='\033[0m' # No Color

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

# Function to monitor restore progress
monitor_restore_progress() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}    Elasticsearch Restore Monitor      ${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
    
    local iteration=0
    local start_time=$(date +%s)
    
    while true; do
        clear
        echo -e "${BLUE}========================================${NC}"
        echo -e "${BLUE}   Real-Time Restore & Recovery Monitor${NC}"
        echo -e "${BLUE}========================================${NC}"
        echo ""
        
        # Get current time and elapsed time
        local current_time=$(date +%s)
        local elapsed=$((current_time - start_time))
        local elapsed_min=$((elapsed / 60))
        local elapsed_sec=$((elapsed % 60))
        
        echo -e "${CYAN}📊 Monitoring Time: ${elapsed_min}m ${elapsed_sec}s${NC}"
        echo -e "${CYAN}🕒 Last Check: $(date '+%Y-%m-%d %H:%M:%S')${NC}"
        echo ""
        
        # === CLUSTER HEALTH OVERVIEW ===
        echo -e "${BLUE}🏥 CLUSTER HEALTH${NC}"
        local health=$(curl_es "GET" "/_cluster/health")
        local status=$(echo "$health" | jq -r '.status // "unknown"')
        local nodes=$(echo "$health" | jq -r '.number_of_nodes // "0"')
        local data_nodes=$(echo "$health" | jq -r '.number_of_data_nodes // "0"')
        local active_shards=$(echo "$health" | jq -r '.active_shards // "0"')
        local relocating=$(echo "$health" | jq -r '.relocating_shards // "0"')
        local initializing=$(echo "$health" | jq -r '.initializing_shards // "0"')
        local unassigned=$(echo "$health" | jq -r '.unassigned_shards // "0"')
        
        case $status in
            "green") echo -e "   Status: 🟢 ${GREEN}$status${NC} | Nodes: $nodes ($data_nodes data) | Shards: $active_shards active" ;;
            "yellow") echo -e "   Status: 🟡 ${YELLOW}$status${NC} | Nodes: $nodes ($data_nodes data) | Shards: $active_shards active" ;;
            "red") echo -e "   Status: 🔴 ${RED}$status${NC} | Nodes: $nodes ($data_nodes data) | Shards: $active_shards active" ;;
        esac
        
        if [ "$relocating" != "0" ] || [ "$initializing" != "0" ] || [ "$unassigned" != "0" ]; then
            echo -e "   Activity: 🔄 Relocating: $relocating | ⏳ Initializing: $initializing | ❌ Unassigned: $unassigned"
        fi
        echo ""
        
        # === ACTIVE RECOVERY OPERATIONS ===
        local recovery=$(curl_es "GET" "/_recovery?active_only=true")
        local all_recovery=$(curl_es "GET" "/_recovery")
        local active_count=$(echo "$recovery" | jq 'to_entries | length' 2>/dev/null || echo 0)
        local total_count=$(echo "$all_recovery" | jq 'to_entries | length' 2>/dev/null || echo 0)
        
        echo -e "${BLUE}🔄 RECOVERY OPERATIONS${NC}"
        echo -e "   Total Recoveries: $total_count | Active: ${YELLOW}$active_count${NC}"
        echo ""
        
        if [ "$active_count" -eq 0 ]; then
            echo -e "${GREEN}✅ No active restore operations${NC}"
            echo ""
        else
            echo -e "${YELLOW}⚡ ACTIVE RECOVERIES - DETAILED VIEW${NC}"
            echo ""
            
            # Get detailed recovery info for active indices
            local active_indices=$(echo "$recovery" | jq -r 'keys[]' 2>/dev/null)
            
            for index in $active_indices; do
                echo -e "${CYAN}📊 Index: $index${NC}"
                
                # Use cat API for clean tabular format like the user's example
                local recovery_details=$(curl_es "GET" "/_cat/recovery/$index?v&h=index,shard,stage,source_type,target_node,bytes_percent,files_percent&s=index,shard" 2>/dev/null)
                
                if [ -n "$recovery_details" ]; then
                    # Display the table with proper formatting
                    echo "$recovery_details" | while IFS= read -r line; do
                        if [[ "$line" == index* ]]; then
                            # Header line
                            echo "   $line"
                        elif [ -n "$line" ]; then
                            # Data line with indentation
                            echo "   $line"
                        fi
                    done
                else
                    # Fallback to JSON format if cat API fails
                    echo "$recovery" | jq -r ".[\"$index\"].shards[] | 
                        \"   🔄 Shard \" + (.id | tostring) + 
                        \" | Stage: \" + (.stage // \"unknown\") + 
                        \" | Progress: \" + (.percent // \"0%\") + 
                        \" | Node: \" + (.target.name // \"unknown\")" 2>/dev/null
                fi
                
                # Additional size information in GB
                local size_info=$(echo "$recovery" | jq -r ".[\"$index\"].shards[] | 
                    if .index.size.total_in_bytes then 
                        \"   📦 Total Size: \" + ((.index.size.total_in_bytes // 0 | tonumber) / 1024 / 1024 / 1024 * 100 | floor / 100 | tostring) + \"GB\" +
                        \" | Recovered: \" + ((.index.size.recovered_in_bytes // 0 | tonumber) / 1024 / 1024 / 1024 * 100 | floor / 100 | tostring) + \"GB\" +
                        \" (\" + (.percent // \"0%\") + \")\"
                    else \"\" end" 2>/dev/null | grep -v "^$")
                
                if [ -n "$size_info" ]; then
                    echo "$size_info"
                fi
                echo ""
            done
        fi
        
        # === RECENT COMPLETED RECOVERIES ===
        echo -e "${BLUE}✅ RECENT COMPLETIONS${NC}"
        local completed=$(echo "$all_recovery" | jq -r 'to_entries | .[] | .key as $index | .value.shards[] | 
            select(.stage == "DONE") | 
            "📄 " + $index + " (Shard " + (.id | tostring) + ") - " + 
            (.stop_time // .start_time // "recent") + 
            if .index.size.total_in_bytes then 
                " | " + ((.index.size.total_in_bytes // 0 | tonumber) / 1024 / 1024 / 1024 * 100 | floor / 100 | tostring) + "GB" 
            else "" end' 2>/dev/null | head -5)
        
        if [ -n "$completed" ]; then
            echo "$completed"
        else
            echo "   No recently completed recoveries"
        fi
        echo ""
        
        # === CURRENT INDICES STATUS ===
        echo -e "${BLUE}📊 INDICES STATUS${NC}"
        local indices_info=$(curl_es "GET" "/_cat/indices?v&h=index,health,status,pri,rep,docs.count,store.size&s=creation.date:desc" 2>/dev/null | head -8)
        echo "$indices_info"
        echo ""
        
        # === DISK USAGE ===
        echo -e "${BLUE}💾 NODE DISK USAGE${NC}"
        curl_es "GET" "/_cat/nodes?v&h=name,disk.used_percent,disk.used,disk.avail&s=disk.used_percent:desc" | head -5
        echo ""
        
        # === S3 REPOSITORIES STATUS ===
        echo -e "${BLUE}📦 S3 REPOSITORIES${NC}"
        local repos=$(curl_es "GET" "/_snapshot/_all" 2>/dev/null | jq -r 'keys[]' 2>/dev/null)
        if [ -n "$repos" ]; then
            for repo in $repos; do
                local repo_info=$(curl_es "GET" "/_snapshot/$repo/_all" 2>/dev/null | jq -r '.snapshots | length' 2>/dev/null)
                echo "   📂 $repo: $repo_info snapshots available"
            done
        else
            echo "   No S3 repositories configured"
        fi
        echo ""
        
        # Check if we should continue monitoring
        if [ "$active_count" -eq 0 ] && [ "$initializing" -eq 0 ] && [ "$relocating" -eq 0 ]; then
            echo -e "${GREEN}🎉 All operations completed! Cluster is stable.${NC}"
            echo ""
            echo -e "${CYAN}Press Enter to continue monitoring or Ctrl+C to exit...${NC}"
            read -t 10 || echo ""
        else
            echo -e "${YELLOW}⏳ Operations in progress... Press Ctrl+C to stop monitoring${NC}"
            echo "🔄 Refreshing in 10 seconds..."
            sleep 10
        fi
        
        iteration=$((iteration + 1))
        
        # Timeout after 4 hours
        if [ $iteration -gt 1440 ]; then
            echo -e "${YELLOW}⚠️  Monitoring timeout (4 hours). Operations may still be running.${NC}"
            break
        fi
    done
}

# Main execution
main() {
    # Check if monitoring active restores directly
    if [[ "${1:-}" == "--monitor" ]]; then
        monitor_restore_progress
        exit 0
    fi
    
    echo "Use --monitor to start monitoring"
}

# Run main function
main "$@"
