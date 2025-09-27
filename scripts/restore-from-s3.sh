#!/bin/bash

# Elasticsearch S3 Restore Script - Vultr Object Storage
# Restore snapshots from SOURCE1 & SOURCE2 to current cluster

set -e

# Configuration - Current Cluster
TARGET_HOST="100.105.46.41:9200"
TARGET_USER="elastic"
TARGET_PASS="K4a8ep8sMJMu4YxD"
TARGET_PROTOCOL="http"  # Current cluster uses HTTP (no SSL)

# S3 Configuration (Vultr Object Storage)
S3_BUCKET="es-snapshots-prod"
S3_ENDPOINT="sgp2.vultrobjects.com"
S3_ACCESS_KEY="1CN27J342DG8VEPIOAUH"
S3_SECRET_KEY="TNnW00nQfqxCxzhp572PyC3U7vjA6vbVlCIRdOYP"

# Repository configurations (SOURCE1 & SOURCE2 only)
SOURCE1_REPO="migre_s3_source1"
SOURCE1_BASE_PATH="snapshots/source1"
SOURCE2_REPO="migre_s3_source2"
SOURCE2_BASE_PATH="snapshots/source2"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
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

# Function to test cluster connection
test_cluster() {
    echo -e "${BLUE}== Testing Cluster Connection ==${NC}"
    echo "Testing connection to cluster at $TARGET_HOST..."
    
    local health=$(curl_es "GET" "/_cluster/health")
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✅ Connected successfully${NC}"
        echo "Cluster info: $(echo $health | jq -r '.cluster_name // "unknown"') - $(echo $health | jq -r '.status // "unknown"') ($(echo $health | jq -r '.number_of_nodes // "0"') nodes)"
        return 0
    else
        echo -e "${RED}❌ Failed to connect to cluster${NC}"
        return 1
    fi
}

# Function to test S3 connectivity
test_s3_connectivity() {
    echo -e "${BLUE}== Testing S3 Connectivity ==${NC}"
    echo "Testing connection to Vultr Object Storage..."
    echo "Bucket: $S3_BUCKET"
    echo "Endpoint: $S3_ENDPOINT"
    
    # Try to register a temporary test repository
    local test_repo_config='{
      "type": "s3",
      "settings": {
        "bucket": "'$S3_BUCKET'",
        "endpoint": "'$S3_ENDPOINT'",
        "protocol": "https",
        "path_style_access": true,
        "base_path": "test-connectivity",
        "client": "default"
      }
    }'
    
    local result=$(curl_es "PUT" "/_snapshot/s3_connectivity_test" "$test_repo_config")
    
    if [[ $(echo "$result" | jq -r '.acknowledged // false') == "true" ]]; then
        echo -e "${GREEN}✅ S3 connectivity test successful${NC}"
        # Clean up test repository
        curl_es "DELETE" "/_snapshot/s3_connectivity_test" > /dev/null 2>&1
        return 0
    else
        echo -e "${RED}❌ S3 connectivity test failed${NC}"
        echo "Error details:"
        echo "$result" | jq -r '.error.caused_by.caused_by.reason // .error.reason // "Unknown error"'
        echo ""
        echo -e "${YELLOW}Possible issues:${NC}"
        echo "1. Bucket '$S3_BUCKET' does not exist or is not accessible"
        echo "2. S3 credentials in keystore are incorrect"
        echo "3. Bucket permissions do not allow Elasticsearch access"
        echo "4. Vultr Object Storage endpoint configuration issue"
        return 1
    fi
}

# Function to register S3 repository
register_s3_repo() {
    local repo_name=$1
    local base_path=$2
    
    echo -e "${BLUE}== Registering S3 Repository: $repo_name ==${NC}"
    
    # Register repository using keystore credentials (Vultr Object Storage optimized)
    echo "Registering repository $repo_name..."
    local repo_config='{
      "type": "s3",
      "settings": {
        "bucket": "'$S3_BUCKET'",
        "endpoint": "'$S3_ENDPOINT'",
        "protocol": "https",
        "path_style_access": true,
        "base_path": "'$base_path'",
        "client": "default",
        "compress": true,
        "chunk_size": "100mb",
        "max_restore_bytes_per_sec": "100mb",
        "max_snapshot_bytes_per_sec": "100mb"
      }
    }'
    
    local result=$(curl_es "PUT" "/_snapshot/$repo_name" "$repo_config")
    
    if [[ $(echo "$result" | jq -r '.acknowledged // false') == "true" ]]; then
        echo -e "${GREEN}✅ Repository $repo_name registered successfully${NC}"
        
        # Verify repository
        echo "Verifying repository $repo_name..."
        local verify_result=$(curl_es "POST" "/_snapshot/$repo_name/_verify")
        
        if [[ $(echo "$verify_result" | jq '.nodes | length') -gt 0 ]]; then
            echo -e "${GREEN}✅ Repository $repo_name verification successful${NC}"
            return 0
        else
            echo -e "${RED}❌ Repository verification failed${NC}"
            echo "Verify result: $verify_result"
            return 1
        fi
    else
        echo -e "${RED}❌ Failed to register repository${NC}"
        echo "Error: $result"
        return 1
    fi
}

# Function to list available snapshots
list_snapshots() {
    local repo_name=$1
    echo -e "${BLUE}== Available Snapshots in $repo_name ==${NC}"
    
    local snapshots=$(curl_es "GET" "/_snapshot/$repo_name/_all")
    local count=$(echo "$snapshots" | jq '.snapshots | length' 2>/dev/null || echo 0)
    
    if [ "$count" -gt 0 ]; then
        echo "Found $count snapshots:"
        echo "$snapshots" | jq -r '.snapshots | sort_by(.start_time_in_millis // .start_time) | reverse | .[] | "📄 " + .snapshot + " (" + .state + ") - " + (.start_time // "unknown") + " - Indices: " + (.indices | length | tostring)'
        echo ""
        return 0
    else
        echo -e "${YELLOW}⚠️  No snapshots found in repository $repo_name${NC}"
        echo "Response: $snapshots"
        return 1
    fi
}

# Function to get latest snapshot
get_latest_snapshot() {
    local repo_name=$1
    local snapshots=$(curl_es "GET" "/_snapshot/$repo_name/_all")
    echo "$snapshots" | jq -r '.snapshots | sort_by(.start_time_in_millis // .start_time) | reverse | .[0].snapshot // empty'
}

# Function to check for existing indices conflicts
check_existing_indices() {
    local source_name=$1
    local snapshot_indices=$2
    
    echo -e "${BLUE}== Checking for Index Conflicts ==${NC}"
    
    # Check if any indices with the prefix already exist
    local existing_indices=$(curl_es "GET" "/_cat/indices/${source_name}_*" 2>/dev/null | wc -l)
    
    if [ "$existing_indices" -gt 0 ]; then
        echo -e "${YELLOW}⚠️  Found existing indices with prefix '${source_name}_':${NC}"
        curl_es "GET" "/_cat/indices/${source_name}_*?v"
        echo ""
        echo -e "${YELLOW}Options:${NC}"
        echo "1) Delete existing indices and restore"
        echo "2) Skip restore (keep existing indices)"
        echo "3) Restore with different timestamp suffix"
        read -p "Choose option (1-3): " -r conflict_option
        
        case $conflict_option in
            1)
                echo -e "${RED}Deleting existing indices with prefix '${source_name}_'...${NC}"
                # Get list of indices to delete
                local indices_to_delete=$(curl_es "GET" "/_cat/indices/${source_name}_*" 2>/dev/null | awk '{print $3}')
                for index in $indices_to_delete; do
                    if [ -n "$index" ]; then
                        echo "Deleting index: $index"
                        curl_es "DELETE" "/$index" > /dev/null
                    fi
                done
                echo -e "${GREEN}✅ Existing indices deleted${NC}"
                return 0
                ;;
            2)
                echo "Restore cancelled - keeping existing indices"
                return 1
                ;;
            3)
                local timestamp=$(date +%Y%m%d_%H%M%S)
                echo "Using suffix: ${source_name}_${timestamp}_"
                # Update source_name for this restore
                source_name="${source_name}_${timestamp}"
                return 0
                ;;
            *)
                echo -e "${RED}Invalid option. Cancelling restore.${NC}"
                return 1
                ;;
        esac
    else
        echo -e "${GREEN}✅ No index conflicts found${NC}"
        return 0
    fi
}

# Function to restore snapshot
restore_snapshot() {
    local repo_name=$1
    local snapshot_name=$2
    local source_name=$3
    
    echo -e "${BLUE}== Restoring Snapshot from $source_name ==${NC}"
    echo "Repository: $repo_name"
    echo "Snapshot: $snapshot_name"
    
    # Get snapshot info
    local snapshot_info=$(curl_es "GET" "/_snapshot/$repo_name/$snapshot_name")
    local indices=$(echo "$snapshot_info" | jq -r '.snapshots[0].indices[]?' 2>/dev/null | head -10)
    local indices_count=$(echo "$snapshot_info" | jq '.snapshots[0].indices | length' 2>/dev/null || echo 0)
    
    echo "Snapshot contains $indices_count indices:"
    local index_array=()
    while IFS= read -r index; do
        if [ -n "$index" ]; then
            echo "  📄 $index"
            index_array+=("$index")
        fi
    done <<< "$indices"
    
    if [ "$indices_count" -gt 10 ]; then
        echo "  ... and $((indices_count - 10)) more indices"
    fi
    
    echo ""
    echo -e "${BLUE}== Index Selection ==${NC}"
    echo "1) Restore all indices with prefix (${source_name}_)"
    echo "2) Restore specific indices only"
    echo "3) Restore all indices without prefix (original names)"
    read -p "Choose restore option (1-3): " -r restore_option
    
    local selected_indices=""
    local rename_pattern=""
    local rename_replacement=""
    local final_prefix=""
    
    case $restore_option in
        1)
            # Original behavior - all indices with prefix
            final_prefix="${source_name}_"
            rename_pattern="(.+)"
            rename_replacement="${source_name}_\$1"
            selected_indices=""
            ;;
        2)
            # Selective restore
            echo ""
            echo "Available indices:"
            for i in "${!index_array[@]}"; do
                echo "$((i+1))) ${index_array[$i]}"
            done
            echo ""
            read -p "Enter index numbers to restore (comma separated, e.g. 1,3): " -r index_selection
            
            # Build selected indices array
            IFS=',' read -ra SELECTED <<< "$index_selection"
            local selected_list=()
            for num in "${SELECTED[@]}"; do
                num=$(echo $num | xargs) # trim whitespace
                if [[ $num =~ ^[0-9]+$ ]] && [ $num -ge 1 ] && [ $num -le ${#index_array[@]} ]; then
                    selected_list+=("${index_array[$((num-1))]}")
                fi
            done
            
            if [ ${#selected_list[@]} -eq 0 ]; then
                echo -e "${RED}No valid indices selected${NC}"
                return 1
            fi
            
            # Join selected indices with comma
            selected_indices=$(IFS=','; echo "${selected_list[*]}")
            
            echo ""
            read -p "Use original names or add prefix? (o=original, p=prefix): " -r naming_option
            if [[ $naming_option =~ ^[Pp]$ ]]; then
                read -p "Enter prefix (default: ${source_name}_): " -r custom_prefix
                custom_prefix=${custom_prefix:-"${source_name}_"}
                final_prefix="$custom_prefix"
                rename_pattern="(.+)"
                rename_replacement="${custom_prefix}\$1"
            else
                final_prefix=""
                rename_pattern=""
                rename_replacement=""
            fi
            ;;
        3)
            # All indices without prefix (original names)
            final_prefix=""
            rename_pattern=""
            rename_replacement=""
            selected_indices=""
            ;;
        *)
            echo -e "${RED}Invalid option${NC}"
            return 1
            ;;
    esac
    
    echo ""
    echo -e "${YELLOW}⚠️  Restore Summary:${NC}"
    if [ -n "$selected_indices" ]; then
        echo "   Selected indices: $selected_indices"
    else
        echo "   All indices will be restored"
    fi
    if [ -n "$final_prefix" ]; then
        echo "   Naming: Original name with prefix '$final_prefix'"
    else
        echo "   Naming: Original names (no prefix)"
    fi
    
    read -p "Continue with restore? (y/N): " -r restore_confirm
    
    if [[ ! $restore_confirm =~ ^[Yy]$ ]]; then
        echo "Restore cancelled"
        return 0
    fi
    
    # Check for existing indices and filter out conflicts
    echo -e "${BLUE}== Checking for Index Conflicts ==${NC}"
    local existing_indices=$(curl_es "GET" "/_cat/indices" | awk '{print $3}' | grep -v "^\." | sort)
    local snapshot_indices_array=()
    local filtered_indices=()
    local skipped_indices=()
    
    # Parse snapshot indices
    while IFS= read -r index; do
        if [ -n "$index" ]; then
            snapshot_indices_array+=("$index")
        fi
    done <<< "$indices"
    
    # Filter selected or all indices
    local indices_to_check=()
    if [ -n "$selected_indices" ]; then
        IFS=',' read -ra SELECTED_LIST <<< "$selected_indices"
        indices_to_check=("${SELECTED_LIST[@]}")
    else
        indices_to_check=("${snapshot_indices_array[@]}")
    fi
    
    # Check each index for conflicts
    for index in "${indices_to_check[@]}"; do
        local index_name="$index"
        
        # Apply naming transformation if exists
        if [ -n "$rename_replacement" ] && [ -n "$rename_pattern" ]; then
            if [[ "$rename_pattern" == "(.+)" ]]; then
                index_name="${rename_replacement//\$1/$index}"
            fi
        fi
        
        # Check if index exists
        if echo "$existing_indices" | grep -q "^${index_name}$"; then
            echo -e "${YELLOW}⚠️  Skipping existing index: $index_name${NC}"
            skipped_indices+=("$index")
        else
            echo -e "${GREEN}✅ Will restore: $index -> $index_name${NC}"
            filtered_indices+=("$index")
        fi
    done
    
    # Show summary
    echo ""
    if [ ${#filtered_indices[@]} -eq 0 ]; then
        echo -e "${RED}❌ No indices to restore (all already exist)${NC}"
        echo "Skipped indices: ${skipped_indices[*]}"
        return 1
    fi
    
    if [ ${#skipped_indices[@]} -gt 0 ]; then
        echo -e "${YELLOW}Skipped existing indices: ${skipped_indices[*]}${NC}"
    fi
    echo -e "${GREEN}Will restore ${#filtered_indices[@]} indices: ${filtered_indices[*]}${NC}"
    
    # Build restore configuration with filtered indices
    local restore_config='{"ignore_unavailable": false, "include_global_state": false, "include_aliases": false'
    
    # Always specify indices (filtered list)
    local filtered_indices_str=$(IFS=','; echo "${filtered_indices[*]}")
    restore_config+=', "indices": "'$filtered_indices_str'"'
    
    # Add rename pattern if specified
    if [ -n "$rename_pattern" ] && [ -n "$rename_replacement" ]; then
        restore_config+=', "rename_pattern": "'$rename_pattern'", "rename_replacement": "'$rename_replacement'"'
    fi
    
    restore_config+='}'
    
    echo ""
    echo -e "${BLUE}== Restore Execution ==${NC}"
    echo "1) Start restore and monitor progress"
    echo "2) Start restore in background (no monitoring)"
    read -p "Choose execution mode (1-2): " -r exec_mode
    
    echo ""
    echo "Restore configuration:"
    echo "$restore_config" | jq '.' 2>/dev/null || echo "$restore_config"
    echo ""
    echo "Starting restore..."
    local result=$(curl_es "POST" "/_snapshot/$repo_name/$snapshot_name/_restore" "$restore_config")
    
    if [[ $(echo "$result" | jq -r '.accepted // false') == "true" ]]; then
        echo -e "${GREEN}✅ Restore started successfully${NC}"
        
        # Auto-fix allocation settings for restored indices (after a delay)
        echo -e "${BLUE}Scheduling auto-allocation fix...${NC}"
        (sleep 30 && 
         echo "Applying auto-allocation settings..." && 
         curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X PUT "http://${TARGET_HOST}/*${final_prefix}*/_settings" \
              -H "Content-Type: application/json" \
              -d '{"index":{"routing.allocation.include._tier_preference":null}}' \
         > /dev/null 2>&1 || true) &
        
        if [ "$exec_mode" = "1" ]; then
            monitor_restore "${final_prefix:-restored}"
        else
            echo -e "${YELLOW}Restore running in background${NC}"
            echo "To monitor progress, run:"
            echo "  ./scripts/monitor-restore.sh"
            echo "Or check manually:"
            echo "  curl -u $TARGET_USER:$TARGET_PASS 'http://$TARGET_HOST/_recovery?active_only=true&pretty'"
        fi
        return 0
    else
        echo -e "${RED}❌ Failed to start restore${NC}"
        echo "Error: $result"
        return 1
    fi
}

# Function to monitor restore progress
monitor_restore() {
    local source_name=$1
    echo -e "${BLUE}Monitoring restore progress for $source_name...${NC}"
    echo "Press Ctrl+C to stop monitoring (restore will continue in background)"
    
    local iteration=0
    while true; do
        local recovery=$(curl_es "GET" "/_recovery?active_only=true")
        local active_count=$(echo "$recovery" | jq 'to_entries | length' 2>/dev/null || echo 0)
        
        if [ "$active_count" -eq 0 ]; then
            echo -e "${GREEN}✅ Restore completed!${NC}"
            
            # Show restored indices
            local restored_indices=$(curl_es "GET" "/_cat/indices/${source_name}_*?v")
            echo ""
            echo "Restored indices:"
            echo "$restored_indices"
            break
        else
            echo "🔄 Restore in progress... ($active_count active recoveries)"
            
            # Show sample recovery info
            echo "$recovery" | jq -r 'to_entries | .[0:3] | .[] | "  📄 " + .key + ": " + (.value.shards[0].stage // "unknown") + " - " + (.value.shards[0].percent // "0%")' 2>/dev/null || true
        fi
        
        sleep 10
        iteration=$((iteration + 1))
        
        # Timeout after 60 minutes
        if [ $iteration -gt 360 ]; then
            echo -e "${YELLOW}⚠️  Monitoring timeout reached. Restore may still be running in background.${NC}"
            break
        fi
    done
}

# Function to restore from specific source
restore_from_source() {
    local source_num=$1
    local repo_name=""
    local base_path=""
    local source_name=""
    
    case $source_num in
        1)
            repo_name="$SOURCE1_REPO"
            base_path="$SOURCE1_BASE_PATH"
            source_name="source1"
            ;;
        2)
            repo_name="$SOURCE2_REPO"
            base_path="$SOURCE2_BASE_PATH"
            source_name="source2"
            ;;
        *)
            echo -e "${RED}❌ Invalid source number: $source_num${NC}"
            echo "Only SOURCE1 (1) and SOURCE2 (2) are supported"
            return 1
            ;;
    esac
    
    echo -e "${CYAN}========================================${NC}"
    echo -e "${CYAN}    Restoring from $source_name (SOURCE$source_num)    ${NC}"
    echo -e "${CYAN}========================================${NC}"
    
    # Test S3 connectivity first
    if ! test_s3_connectivity; then
        echo -e "${RED}Cannot proceed without S3 connectivity${NC}"
        return 1
    fi
    
    echo ""
    
    # Register repository
    if ! register_s3_repo "$repo_name" "$base_path"; then
        echo -e "${RED}Cannot proceed without repository registration${NC}"
        return 1
    fi
    
    echo ""
    
    # List available snapshots
    if ! list_snapshots "$repo_name"; then
        echo -e "${RED}No snapshots available for restore${NC}"
        return 1
    fi
    
    # Get latest snapshot
    local latest_snapshot=$(get_latest_snapshot "$repo_name")
    if [ -z "$latest_snapshot" ]; then
        echo -e "${RED}❌ No snapshots found in repository${NC}"
        return 1
    fi
    
    echo -e "${GREEN}Latest snapshot: $latest_snapshot${NC}"
    read -p "Use latest snapshot '$latest_snapshot'? (Y/n): " -r use_latest
    
    local snapshot_to_restore="$latest_snapshot"
    if [[ $use_latest =~ ^[Nn]$ ]]; then
        read -p "Enter snapshot name to restore: " -r snapshot_to_restore
    fi
    
    echo ""
    
    # Restore snapshot
    restore_snapshot "$repo_name" "$snapshot_to_restore" "$source_name"
}

# Function to show cluster status
show_cluster_status() {
    echo -e "${BLUE}== Cluster Status ==${NC}"
    
    local health=$(curl_es "GET" "/_cluster/health")
    local status=$(echo "$health" | jq -r '.status // "unknown"')
    local nodes=$(echo "$health" | jq -r '.number_of_nodes // "unknown"')
    local indices_count=$(echo "$health" | jq -r '.active_primary_shards // "unknown"')
    
    case $status in
        "green")
            echo -e "   🟢 Cluster health: ${GREEN}$status${NC} ($nodes nodes, $indices_count shards)"
            ;;
        "yellow")
            echo -e "   🟡 Cluster health: ${YELLOW}$status${NC} ($nodes nodes, $indices_count shards)"
            ;;
        "red")
            echo -e "   🔴 Cluster health: ${RED}$status${NC} ($nodes nodes, $indices_count shards)"
            ;;
        *)
            echo -e "   ❓ Cluster health: $status ($nodes nodes, $indices_count shards)"
            ;;
    esac
    
    echo ""
    echo "Current indices:"
    curl_es "GET" "/_cat/indices?v&s=index" | head -20
}

# Function to show menu
show_menu() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}        S3 Restore Menu                 ${NC}"
    echo -e "${BLUE}     (SOURCE1 & SOURCE2 Only)          ${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
    echo "1) Restore from SOURCE1"
    echo "2) Restore from SOURCE2"  
    echo "3) Restore from both SOURCE1 and SOURCE2"
    echo "4) Test S3 connectivity"
    echo "5) Show cluster status"
    echo "6) List registered repositories"
    echo "7) Exit"
    echo ""
}

# Function to list repositories
list_repositories() {
    echo -e "${BLUE}== Registered Repositories ==${NC}"
    local repos=$(curl_es "GET" "/_snapshot/_all")
    echo "$repos" | jq '.' 2>/dev/null || echo "$repos"
}

# Main execution
main() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}     Elasticsearch S3 Restore          ${NC}"
    echo -e "${BLUE}      Vultr Object Storage              ${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
    
    # Test connection
    if ! test_cluster; then
        echo -e "${RED}Cannot proceed without cluster connection${NC}"
        exit 1
    fi
    
    echo ""
    
    # Interactive menu
    while true; do
        show_menu
        read -p "Select option (1-7): " -r choice
        
        case $choice in
            1)
                restore_from_source 1
                echo ""
                ;;
            2)
                restore_from_source 2
                echo ""
                ;;
            3)
                echo -e "${CYAN}Restoring from both SOURCE1 and SOURCE2...${NC}"
                echo ""
                restore_from_source 1
                echo ""
                restore_from_source 2
                echo ""
                ;;
            4)
                test_s3_connectivity
                echo ""
                ;;
            5)
                show_cluster_status
                echo ""
                ;;
            6)
                list_repositories
                echo ""
                ;;
            7)
                echo -e "${GREEN}Goodbye!${NC}"
                exit 0
                ;;
            *)
                echo -e "${RED}Invalid option. Please select 1-7.${NC}"
                echo ""
                ;;
        esac
    done
}

# Show help if requested
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "Elasticsearch S3 Restore Script - Vultr Object Storage"
    echo ""
    echo "This script restores snapshots from SOURCE1 and SOURCE2 to current cluster."
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  -h, --help       Show this help message"
    echo "  --source1        Restore from SOURCE1 only"
    echo "  --source2        Restore from SOURCE2 only"
    echo "  --both           Restore from both sources"
    echo "  --status         Show cluster status only"
    echo ""
    echo "Default behavior: Interactive menu"
    exit 0
fi

# Handle command line arguments
case "${1:-}" in
    --source1)
        test_cluster && restore_from_source 1
        exit $?
        ;;
    --source2)
        test_cluster && restore_from_source 2
        exit $?
        ;;
    --both)
        if test_cluster; then
            restore_from_source 1
            restore_from_source 2
        fi
        exit $?
        ;;
    --status)
        test_cluster && show_cluster_status
        exit $?
        ;;
    "")
        # Default behavior - interactive menu
        ;;
    *)
        echo "Unknown option: $1"
        echo "Use -h or --help for usage information"
        exit 1
        ;;
esac

# Run main function
main "$@"