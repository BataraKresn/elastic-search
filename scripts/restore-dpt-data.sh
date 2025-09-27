#!/bin/bash

# ====================================================================
# DPT_DATA Restore Script - Large Index (389GB)
# ====================================================================
# Purpose: Restore dpt_data index from SOURCE4 S3 repository
# Size: 389GB - requires optimized memory allocation
# Memory: 23GB JVM heap allocated for large operations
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

# S3 Configuration - Vultr Object Storage
S3_BUCKET="es-snapshots-prod"
S3_ENDPOINT="sgp2.vultrobjects.com"
S3_ACCESS_KEY="1CN27J342DG8VEPIOAUH"
S3_SECRET_KEY="TNnW00nQfqxCzh572PyC3U7vjA6vbVlCIRdOYP"
S3_BASE_PATH="SOURCE4"

# Repository Configuration
REPO_NAME="source4_repo_large"
SNAPSHOT_NAME="latest"

# Target Index
TARGET_INDEX="dpt_data"

# ====================
# Helper Functions
# ====================

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_section() {
    echo -e "\n${CYAN}================================${NC}"
    echo -e "${CYAN} $1${NC}"
    echo -e "${CYAN}================================${NC}\n"
}

# Function to check if index exists
check_index_exists() {
    local index_name=$1
    local response=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_cat/indices/${index_name}" 2>/dev/null || true)
    if [[ -n "$response" ]]; then
        return 0
    else
        return 1
    fi
}

# Function to get index size
get_index_size() {
    local index_name=$1
    curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_cat/indices/${index_name}?h=store.size&bytes=gb" 2>/dev/null || echo "0gb"
}

# Function to monitor restore progress
monitor_restore_progress() {
    local restore_id=$1
    
    log_info "Monitoring restore progress for: ${restore_id}"
    
    while true; do
        local status=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_snapshot/_status" | jq -r '.snapshots[0].state // "INIT"' 2>/dev/null || echo "UNKNOWN")
        
        if [[ "$status" == "SUCCESS" ]]; then
            log_success "Restore completed successfully!"
            break
        elif [[ "$status" == "FAILED" ]]; then
            log_error "Restore failed!"
            curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_snapshot/_status" | jq .
            exit 1
        else
            local progress=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_recovery/${TARGET_INDEX}" 2>/dev/null | jq -r ".${TARGET_INDEX}.shards[0].index.percent // \"0%\"" 2>/dev/null || echo "0%")
            log_info "Restore in progress... Status: ${status}, Progress: ${progress}"
            sleep 30
        fi
    done
}

# ====================
# Main Restore Process
# ====================

main() {
    log_section "DPT_DATA Large Index Restore - Starting Process"
    
    # Step 1: Check current cluster health
    log_info "Checking current cluster health..."
    local cluster_health=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_cluster/health" | jq -r '.status')
    log_info "Current cluster status: ${cluster_health}"
    
    # Step 2: Check if target index already exists
    if check_index_exists "${TARGET_INDEX}"; then
        local current_size=$(get_index_size "${TARGET_INDEX}")
        log_warning "Index '${TARGET_INDEX}' already exists with size: ${current_size}"
        read -p "Do you want to delete and re-restore? (y/N): " confirm
        if [[ $confirm != [yY] ]]; then
            log_info "Restore cancelled by user"
            exit 0
        fi
        
        log_info "Deleting existing index: ${TARGET_INDEX}"
        curl -s -u ${TARGET_USER}:${TARGET_PASS} -X DELETE "${TARGET_HOST}/${TARGET_INDEX}" || true
        sleep 5
    fi
    
    # Step 3: Create S3 repository with insecure settings
    log_info "Creating/updating SOURCE4 repository with large index settings..."
    
    cat > /tmp/repo_config.json << EOF
{
  "type": "s3",
  "settings": {
    "bucket": "${S3_BUCKET}",
    "endpoint": "${S3_ENDPOINT}",
    "access_key": "${S3_ACCESS_KEY}",
    "secret_key": "${S3_SECRET_KEY}",
    "base_path": "${S3_BASE_PATH}",
    "compress": true,
    "chunk_size": "1gb",
    "max_restore_bytes_per_sec": "100mb"
  }
}
EOF
    
    # Allow insecure settings temporarily
    curl -s -u ${TARGET_USER}:${TARGET_PASS} -X PUT "${TARGET_HOST}/_cluster/settings" \
        -H "Content-Type: application/json" \
        -d '{"persistent": {"repositories.s3.allow_insecure_settings": true}}' || true
    
    sleep 2
    
    # Create repository
    local repo_response=$(curl -s -w "%{http_code}" -u ${TARGET_USER}:${TARGET_PASS} -X PUT "${TARGET_HOST}/_snapshot/${REPO_NAME}" \
        -H "Content-Type: application/json" \
        -d @/tmp/repo_config.json)
    
    if [[ "${repo_response: -3}" != "200" ]]; then
        log_error "Failed to create repository. Response: ${repo_response}"
        exit 1
    fi
    
    log_success "Repository created successfully"
    
    # Step 4: List available snapshots
    log_info "Checking available snapshots..."
    local snapshots=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_snapshot/${REPO_NAME}/_all" | jq -r '.snapshots[].snapshot')
    
    if [[ -z "$snapshots" ]]; then
        log_error "No snapshots found in repository"
        exit 1
    fi
    
    log_info "Available snapshots:"
    echo "$snapshots"
    
    # Use latest snapshot
    local latest_snapshot=$(echo "$snapshots" | tail -1)
    log_info "Using snapshot: ${latest_snapshot}"
    
    # Step 5: Check if dpt_data exists in snapshot
    log_info "Checking if ${TARGET_INDEX} exists in snapshot..."
    local snapshot_indices=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_snapshot/${REPO_NAME}/${latest_snapshot}" | jq -r '.snapshots[0].indices[]' 2>/dev/null || echo "")
    
    if [[ ! "$snapshot_indices" =~ $TARGET_INDEX ]]; then
        log_error "${TARGET_INDEX} not found in snapshot. Available indices:"
        echo "$snapshot_indices"
        exit 1
    fi
    
    log_success "${TARGET_INDEX} found in snapshot"
    
    # Step 6: Start restore with optimized settings
    log_section "Starting Large Index Restore Process"
    
    cat > /tmp/restore_config.json << EOF
{
  "indices": "${TARGET_INDEX}",
  "ignore_unavailable": true,
  "include_global_state": false,
  "rename_pattern": "(.+)",
  "rename_replacement": "\$1",
  "include_aliases": false,
  "index_settings": {
    "index.number_of_replicas": 0,
    "index.refresh_interval": "30s",
    "index.merge.scheduler.max_thread_count": 1,
    "index.translog.flush_threshold_size": "1gb",
    "index.recovery.max_bytes_per_sec": "200mb"
  }
}
EOF
    
    log_info "Initiating restore for ${TARGET_INDEX} (389GB)..."
    log_warning "This is a large restore operation that may take several hours"
    
    local restore_response=$(curl -s -w "%{http_code}" -u ${TARGET_USER}:${TARGET_PASS} -X POST "${TARGET_HOST}/_snapshot/${REPO_NAME}/${latest_snapshot}/_restore" \
        -H "Content-Type: application/json" \
        -d @/tmp/restore_config.json)
    
    if [[ "${restore_response: -3}" != "200" ]]; then
        log_error "Failed to start restore. Response: ${restore_response}"
        exit 1
    fi
    
    log_success "Restore initiated successfully!"
    
    # Step 7: Monitor progress
    monitor_restore_progress "${TARGET_INDEX}"
    
    # Step 8: Re-enable replica after restore (optional)
    log_info "Setting replica count to 1..."
    curl -s -u ${TARGET_USER}:${TARGET_PASS} -X PUT "${TARGET_HOST}/${TARGET_INDEX}/_settings" \
        -H "Content-Type: application/json" \
        -d '{"index": {"number_of_replicas": 1}}' || true
    
    # Step 9: Final verification
    log_section "Restore Verification"
    
    local final_size=$(get_index_size "${TARGET_INDEX}")
    local doc_count=$(curl -s -u ${TARGET_USER}:${TARGET_PASS} "${TARGET_HOST}/_cat/count/${TARGET_INDEX}?h=count" 2>/dev/null || echo "0")
    
    log_success "Restore completed successfully!"
    log_info "Index: ${TARGET_INDEX}"
    log_info "Final size: ${final_size}"
    log_info "Document count: ${doc_count}"
    
    # Clean up temp files
    rm -f /tmp/repo_config.json /tmp/restore_config.json
    
    log_section "DPT_DATA Restore Process Completed"
}

# ====================
# Script Execution
# ====================

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi