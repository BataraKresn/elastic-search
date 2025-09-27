#!/bin/bash

# ====================================================================
# SOURCE4 S3 Restore Script - Vultr Object Storage Integration
# ====================================================================
# Purpose: Restore DPT & KTP Dukungan indices from SOURCE4 S3 repository
# Target Indices (with docs.count > 0): 
#   📊 DPT Data: dpt_combined, combined_data, dpt_data_vtes, 
#               dpt_data_vmax, dpt_data_vtes2
#   🆔 KTP Data: ktp_dukungan, ktp_dukungan_1, ktp_dukungan_3, ktpdukungan
# 
# Total: 9 electoral and ID support indices (excludes empty ktp_dukungan_2)
# Created: 2025-09-27 17:30:00
# ====================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# ====================
# Configuration Settings
# ====================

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

# SOURCE4 Repository configuration  
SOURCE4_REPO="migre_s3_source4"
SOURCE4_BASE_PATH="snapshots/source4"

# Indices to restore from SOURCE4 - DPT & KTP Dukungan data (with docs.count > 0 only)
INDICES_TO_RESTORE=(
    "dpt_combined"
    "combined_data"
    "ktp_dukungan"
    "ktp_dukungan_1"
    "ktp_dukungan_3"
    "ktpdukungan"
    "dpt_data_vtes"
    "dpt_data_vmax"
    "dpt_data_vtes2"
)

# Global variables for processing
AVAILABLE_INDICES=()
INDICES_TO_RESTORE_FINAL=()

# ====================
# Helper Functions
# ====================

# Function to make authenticated requests to Elasticsearch
curl_es() {
    local method=$1
    local endpoint=$2
    local data=${3:-}
    
    if [ -n "$data" ]; then
        curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X "$method" "${TARGET_PROTOCOL}://${TARGET_HOST}${endpoint}" \
             -H "Content-Type: application/json" \
             -d "$data"
    else
        curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X "$method" "${TARGET_PROTOCOL}://${TARGET_HOST}${endpoint}"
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
    
    # Configure test S3 credentials first
    echo "Setting up test S3 client credentials..."
    local creds_result=$(curl_es "POST" "/_nodes/reload_secure_settings")
    
    # Try to register a temporary test repository with direct credentials
    local test_repo_config='{
      "type": "s3",
      "settings": {
        "bucket": "'$S3_BUCKET'",
        "endpoint": "'$S3_ENDPOINT'",
        "protocol": "https",
        "path_style_access": true,
        "base_path": "test-connectivity"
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
        return 1
    fi
}

# Function to register SOURCE4 S3 repository
register_source4_repo() {
    echo -e "${BLUE}== Registering SOURCE4 S3 Repository ==${NC}"
    
    # Register repository using keystore credentials (already set up)
    echo "Registering repository $SOURCE4_REPO with keystore credentials..."
    local repo_config='{
      "type": "s3",
      "settings": {
        "bucket": "'$S3_BUCKET'",
        "endpoint": "'$S3_ENDPOINT'",
        "client": "default",
        "base_path": "'$SOURCE4_BASE_PATH'"
      }
    }'
    
    local result=$(curl_es "PUT" "/_snapshot/$SOURCE4_REPO" "$repo_config")
    
    if [[ $(echo "$result" | jq -r '.acknowledged // false') == "true" ]]; then
        echo -e "${GREEN}✅ Repository $SOURCE4_REPO registered successfully${NC}"
        
        # Verify repository
        echo "Verifying repository $SOURCE4_REPO..."
        local verify_result=$(curl_es "POST" "/_snapshot/$SOURCE4_REPO/_verify")
        
        if [[ $(echo "$verify_result" | jq '.nodes | length') -gt 0 ]]; then
            echo -e "${GREEN}✅ Repository $SOURCE4_REPO verification successful${NC}"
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
    echo -e "${BLUE}== Available Snapshots in SOURCE4 ==${NC}"
    
    local snapshots=$(curl_es "GET" "/_snapshot/$SOURCE4_REPO/_all")
    local count=$(echo "$snapshots" | jq '.snapshots | length' 2>/dev/null || echo 0)
    
    if [ "$count" -gt 0 ]; then
        echo "Found $count snapshots:"
        echo "$snapshots" | jq -r '.snapshots | sort_by(.start_time_in_millis // .start_time) | reverse | .[] | "📄 " + .snapshot + " (" + .state + ") - " + (.start_time // "unknown") + " - Indices: " + (.indices | length | tostring)'
        echo ""
        return 0
    else
        echo -e "${YELLOW}⚠️  No snapshots found in repository $SOURCE4_REPO${NC}"
        echo "Response: $snapshots"
        return 1
    fi
}

# Function to get latest snapshot
get_latest_snapshot() {
    local snapshots=$(curl_es "GET" "/_snapshot/$SOURCE4_REPO/_all")
    echo "$snapshots" | jq -r '.snapshots | sort_by(.start_time_in_millis // .start_time) | reverse | .[0].snapshot // empty'
}

# Function to check which indices exist in snapshot
check_indices_in_snapshot() {
    local snapshot_name=$1
    echo -e "${BLUE}== Checking Available Indices in Snapshot ==${NC}"
    
    local snapshot_info=$(curl_es "GET" "/_snapshot/$SOURCE4_REPO/$snapshot_name")
    local all_indices=$(echo "$snapshot_info" | jq -r '.snapshots[0].indices[]?' 2>/dev/null)
    
    echo "Checking for required indices in snapshot '$snapshot_name':"
    
    local available_indices=()
    local missing_indices=()
    
    for index in "${INDICES_TO_RESTORE[@]}"; do
        if echo "$all_indices" | grep -q "^${index}$"; then
            echo -e "  ✅ ${GREEN}$index${NC} - Available"
            available_indices+=("$index")
        else
            echo -e "  ❌ ${RED}$index${NC} - Not found"
            missing_indices+=("$index")
        fi
    done
    
    echo ""
    echo "Summary:"
    echo "  Available indices: ${#available_indices[@]} of ${#INDICES_TO_RESTORE[@]}"
    echo "  Missing indices: ${#missing_indices[@]}"
    
    if [ ${#missing_indices[@]} -gt 0 ]; then
        echo -e "${YELLOW}Missing indices: ${missing_indices[*]}${NC}"
    fi
    
    if [ ${#available_indices[@]} -eq 0 ]; then
        echo -e "${RED}❌ None of the required indices are available in this snapshot${NC}"
        return 1
    fi
    
    # Export available indices for restore function
    AVAILABLE_INDICES=("${available_indices[@]}")
    return 0
}

# Function to check for existing indices conflicts
check_existing_indices() {
    echo -e "${BLUE}== Checking for Index Conflicts ==${NC}"
    
    local existing_indices=$(curl_es "GET" "/_cat/indices" | awk '{print $3}' | grep -v "^\." | sort)
    local conflicting_indices=()
    local safe_indices=()
    
    for index in "${AVAILABLE_INDICES[@]}"; do
        # Check if index exists (both original name and with source4_ prefix)
        local original_exists=false
        local prefixed_exists=false
        
        if echo "$existing_indices" | grep -q "^${index}$"; then
            original_exists=true
        fi
        
        if echo "$existing_indices" | grep -q "^source4_${index}$"; then
            prefixed_exists=true
        fi
        
        if [ "$original_exists" = true ] || [ "$prefixed_exists" = true ]; then
            conflicting_indices+=("$index")
            if [ "$original_exists" = true ]; then
                echo -e "  ⚠️  ${YELLOW}Conflict: '$index' already exists${NC}"
            fi
            if [ "$prefixed_exists" = true ]; then
                echo -e "  ⚠️  ${YELLOW}Conflict: 'source4_$index' already exists${NC}"
            fi
        else
            safe_indices+=("$index")
            echo -e "  ✅ ${GREEN}Safe to restore: $index${NC}"
        fi
    done
    
    echo ""
    
    if [ ${#conflicting_indices[@]} -gt 0 ]; then
        echo -e "${YELLOW}Found ${#conflicting_indices[@]} conflicting indices${NC}"
        echo "Options:"
        echo "1) Skip conflicting indices (restore only safe ones)"
        echo "2) Delete existing indices and restore all"
        echo "3) Cancel restore"
        echo ""
        read -p "Choose option (1-3): " -r conflict_option
        
        case $conflict_option in
            1)
                echo -e "${YELLOW}Will skip conflicting indices and restore only safe ones${NC}"
                INDICES_TO_RESTORE_FINAL=("${safe_indices[@]}")
                if [ ${#safe_indices[@]} -eq 0 ]; then
                    echo -e "${RED}❌ No indices to restore after skipping conflicts${NC}"
                    return 1
                fi
                ;;
            2)
                echo -e "${RED}Deleting conflicting indices...${NC}"
                for index in "${conflicting_indices[@]}"; do
                    # Delete original name if exists
                    if echo "$existing_indices" | grep -q "^${index}$"; then
                        echo "Deleting index: $index"
                        curl_es "DELETE" "/$index" > /dev/null
                    fi
                    # Delete prefixed name if exists
                    if echo "$existing_indices" | grep -q "^source4_${index}$"; then
                        echo "Deleting index: source4_$index"
                        curl_es "DELETE" "/source4_$index" > /dev/null
                    fi
                done
                echo -e "${GREEN}✅ Conflicting indices deleted${NC}"
                INDICES_TO_RESTORE_FINAL=("${AVAILABLE_INDICES[@]}")
                ;;
            3)
                echo "Restore cancelled"
                return 1
                ;;
            *)
                echo -e "${RED}Invalid option. Cancelling restore.${NC}"
                return 1
                ;;
        esac
    else
        echo -e "${GREEN}✅ No index conflicts found${NC}"
        INDICES_TO_RESTORE_FINAL=("${AVAILABLE_INDICES[@]}")
    fi
    
    return 0
}

# Function to restore snapshot with specific indices
restore_snapshot() {
    local snapshot_name=$1
    
    echo -e "${BLUE}== Restoring Snapshot from SOURCE4 ==${NC}"
    echo "Repository: $SOURCE4_REPO"
    echo "Snapshot: $snapshot_name"
    echo ""
    
    echo -e "${BLUE}== Restore Configuration ==${NC}"
    echo "1) Restore with original names"
    echo "2) Restore with 'source4_' prefix"
    read -p "Choose naming option (1-2): " -r naming_option
    
    local rename_pattern=""
    local rename_replacement=""
    local final_prefix=""
    
    case $naming_option in
        1)
            echo "Will restore with original names"
            final_prefix=""
            ;;
        2)
            echo "Will restore with 'source4_' prefix"
            rename_pattern="(.+)"
            rename_replacement="source4_\$1"
            final_prefix="source4_"
            ;;
        *)
            echo -e "${RED}Invalid option${NC}"
            return 1
            ;;
    esac
    
    echo ""
    echo -e "${YELLOW}⚠️  Restore Summary:${NC}"
    echo "   Indices to restore: ${INDICES_TO_RESTORE_FINAL[*]}"
    if [ -n "$final_prefix" ]; then
        echo "   Naming: Original name with prefix '$final_prefix'"
    else
        echo "   Naming: Original names"
    fi
    echo ""
    
    read -p "Continue with restore? (y/N): " -r restore_confirm
    
    if [[ ! $restore_confirm =~ ^[Yy]$ ]]; then
        echo "Restore cancelled"
        return 0
    fi
    
    # Build restore configuration
    local indices_str=$(IFS=','; echo "${INDICES_TO_RESTORE_FINAL[*]}")
    local restore_config='{"ignore_unavailable": false, "include_global_state": false, "include_aliases": false, "indices": "'$indices_str'"'
    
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
    local result=$(curl_es "POST" "/_snapshot/$SOURCE4_REPO/$snapshot_name/_restore" "$restore_config")
    
    if [[ $(echo "$result" | jq -r '.accepted // true') == "true" ]]; then
        echo -e "${GREEN}✅ Restore started successfully${NC}"
        
        # Auto-fix allocation settings for restored indices (after a delay)
        echo -e "${BLUE}Scheduling auto-allocation fix...${NC}"
        (sleep 30 && 
         echo "Applying auto-allocation settings..." && 
         if [ -n "$final_prefix" ]; then
             curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X PUT "${TARGET_PROTOCOL}://${TARGET_HOST}/${final_prefix}*/_settings" \
                  -H "Content-Type: application/json" \
                  -d '{"index":{"routing.allocation.include._tier_preference":null}}'
         else
             for index in "${INDICES_TO_RESTORE_FINAL[@]}"; do
                 curl -s -u "${TARGET_USER}:${TARGET_PASS}" -X PUT "${TARGET_PROTOCOL}://${TARGET_HOST}/${index}/_settings" \
                      -H "Content-Type: application/json" \
                      -d '{"index":{"routing.allocation.include._tier_preference":null}}'
             done
         fi
         > /dev/null 2>&1 || true) &
        
        if [ "$exec_mode" = "1" ]; then
            monitor_restore "$final_prefix"
        else
            echo -e "${YELLOW}Restore running in background${NC}"
            echo "To monitor progress, run:"
            echo "  ./scripts/monitor-restore.sh"
            echo "Or check manually:"
            echo "  curl -u $TARGET_USER:$TARGET_PASS '$TARGET_PROTOCOL://$TARGET_HOST/_recovery?active_only=true&pretty'"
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
    local prefix=$1
    echo -e "${BLUE}Monitoring restore progress for SOURCE4 indices...${NC}"
    echo "Press Ctrl+C to stop monitoring (restore will continue in background)"
    
    local iteration=0
    while true; do
        local recovery=$(curl_es "GET" "/_recovery?active_only=true")
        local active_count=$(echo "$recovery" | jq 'to_entries | length' 2>/dev/null || echo 0)
        
        if [ "$active_count" -eq 0 ]; then
            echo -e "${GREEN}✅ Restore completed!${NC}"
            
            # Show restored indices
            echo ""
            echo "Restored indices:"
            if [ -n "$prefix" ]; then
                curl_es "GET" "/_cat/indices/${prefix}*?v&s=index"
            else
                # Show our specific indices
                for index in "${INDICES_TO_RESTORE_FINAL[@]}"; do
                    curl_es "GET" "/_cat/indices/${index}?v" 2>/dev/null || echo "Index $index not found"
                done
            fi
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

# Function to show what indices will be restored
show_target_indices() {
    echo -e "${BLUE}== TARGET INDICES FOR RESTORE ==${NC}"
    echo "The following indices will be restored from SOURCE4:"
    echo ""
    echo "📊 DPT (Daftar Pemilih Tetap) Data:"
    echo "  1. dpt_combined - Combined DPT data (1.17M docs, 216MB)"
    echo "  2. combined_data - General combined dataset (87.5K docs, 16MB)"
    echo "  3. dpt_data_vtes - DPT voter testing data (9.5K docs, 1.7MB)"
    echo "  4. dpt_data_vmax - DPT maximum voter data (31.5M docs, 7.8GB)"
    echo "  5. dpt_data_vtes2 - DPT voter testing data v2 (8K docs, 1.9MB)"
    echo ""
    echo "🆔 KTP Dukungan (ID Support) Data:"
    echo "  6. ktp_dukungan - Main KTP support data (1.13M docs, 1.5GB)"
    echo "  7. ktp_dukungan_1 - KTP support batch 1 (868K docs, 991MB)"
    echo "  8. ktp_dukungan_3 - KTP support batch 3 (1.12M docs, 1.3GB)"
    echo "  9. ktpdukungan - Alternative KTP support format (1.15M docs, 1.6GB)"
    echo ""
    echo "Total: ${#INDICES_TO_RESTORE[@]} indices (Mixed DPT & KTP datasets)"
    echo ""
    echo "📋 EXCLUDED from restore (empty or system indices):"
    echo "  ❌ ktp_dukungan_2 - Empty (only 2 docs, 133KB)"
    echo ""
    echo "Index Categories:"
    echo "  📊 DPT Data: Electoral voter databases"
    echo "  🆔 KTP Data: ID card support and validation data"
    echo "  ⚠️  WARNING: These indices may contain large datasets requiring optimized allocation"
}

# Main execution function
main() {
    echo -e "${CYAN}========================================${NC}"
    echo -e "${CYAN}     SOURCE4 S3 Restore Script         ${NC}"
    echo -e "${CYAN}       Vultr Object Storage            ${NC}"
    echo -e "${CYAN}   DPT & KTP Dukungan Data Restore     ${NC}"
    echo -e "${CYAN}     (9 Electoral & ID Datasets)       ${NC}"
    echo -e "${CYAN}========================================${NC}"
    echo ""
    
    # Show target indices
    show_target_indices
    echo ""
    
    # Test connection
    if ! test_cluster; then
        echo -e "${RED}Cannot proceed without cluster connection${NC}"
        exit 1
    fi
    
    echo ""
    
    # Skip S3 connectivity test - use keystore credentials directly
    echo -e "${BLUE}== Skipping S3 Test - Using Keystore Credentials ==${NC}"
    echo "Using secure keystore credentials for S3 access..."
    
    echo ""
    
    # Register SOURCE4 repository
    if ! register_source4_repo; then
        echo -e "${RED}Cannot proceed without repository registration${NC}"
        exit 1
    fi
    
    echo ""
    
    # List available snapshots
    if ! list_snapshots; then
        echo -e "${RED}No snapshots available for restore${NC}"
        exit 1
    fi
    
    # Get latest snapshot
    local latest_snapshot=$(get_latest_snapshot)
    if [ -z "$latest_snapshot" ]; then
        echo -e "${RED}❌ No snapshots found in repository${NC}"
        exit 1
    fi
    
    echo -e "${GREEN}Latest snapshot: $latest_snapshot${NC}"
    read -p "Use latest snapshot '$latest_snapshot'? (Y/n): " -r use_latest
    
    local snapshot_to_restore="$latest_snapshot"
    if [[ $use_latest =~ ^[Nn]$ ]]; then
        read -p "Enter snapshot name to restore: " -r snapshot_to_restore
    fi
    
    echo ""
    
    # Check which indices are available in the snapshot
    if ! check_indices_in_snapshot "$snapshot_to_restore"; then
        echo -e "${RED}Cannot proceed without required indices${NC}"
        exit 1
    fi
    
    echo ""
    
    # Check for existing indices conflicts
    if ! check_existing_indices; then
        echo -e "${RED}Cannot proceed due to index conflicts${NC}"
        exit 1
    fi
    
    echo ""
    
    # Restore snapshot
    restore_snapshot "$snapshot_to_restore"
}

# Show help if requested
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "SOURCE4 S3 Restore Script - Vultr Object Storage"
    echo ""
    echo "This script restores DPT & KTP Dukungan indices from SOURCE4:"
    echo ""
    echo "📊 DPT (Daftar Pemilih Tetap) Data:"
    echo "  - dpt_combined (1.17M docs), combined_data (87.5K docs)"
    echo "  - dpt_data_vtes (9.5K docs), dpt_data_vmax (31.5M docs), dpt_data_vtes2 (8K docs)"
    echo ""
    echo "🆔 KTP Dukungan (ID Support) Data:"
    echo "  - ktp_dukungan (1.13M docs), ktp_dukungan_1 (868K docs)"
    echo "  - ktp_dukungan_3 (1.12M docs), ktpdukungan (1.15M docs)"
    echo ""
    echo "Total: 9 indices with data (excludes empty ktp_dukungan_2)"
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  -h, --help       Show this help message"
    echo "  --status         Show cluster status only"
    echo "  --list-indices   Show target indices only"
    echo ""
    echo "Default behavior: Interactive restore process"
    exit 0
fi

# Handle command line arguments
case "${1:-}" in
    --status)
        test_cluster && show_cluster_status
        exit $?
        ;;
    --list-indices)
        show_target_indices
        exit 0
        ;;
    "")
        # Default behavior - interactive restore
        ;;
    *)
        echo "Unknown option: $1"
        echo "Use -h or --help for usage information"
        exit 1
        ;;
esac

# Run main function
main "$@"