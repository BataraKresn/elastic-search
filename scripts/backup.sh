#!/bin/bash

# Backup script untuk Elasticsearch indices
source .env

BASE_URL="http://100.105.46.41:9200"
AUTH="elastic:${ELASTIC_PASSWORD}"
BACKUP_REPO="backup_repository"
BACKUP_PATH="/data/elasticsearch-backups"

echo "=== Elasticsearch Backup Script ==="
echo "Timestamp: $(date)"

# Create backup directory if not exists
sudo mkdir -p ${BACKUP_PATH}
sudo chown -R 1000:1000 ${BACKUP_PATH}

# Register backup repository
echo "Registering backup repository..."
curl -s -u "${AUTH}" -X PUT "${BASE_URL}/_snapshot/${BACKUP_REPO}" \
  -H 'Content-Type: application/json' \
  -d "{
    \"type\": \"fs\",
    \"settings\": {
      \"location\": \"${BACKUP_PATH}\",
      \"compress\": true,
      \"chunk_size\": \"1gb\",
      \"max_restore_bytes_per_sec\": \"100mb\",
      \"max_snapshot_bytes_per_sec\": \"100mb\"
    }
  }" | jq '.'

# Create snapshot with timestamp
SNAPSHOT_NAME="snapshot_$(date +%Y%m%d_%H%M%S)"
echo "Creating snapshot: ${SNAPSHOT_NAME}"

curl -s -u "${AUTH}" -X PUT "${BASE_URL}/_snapshot/${BACKUP_REPO}/${SNAPSHOT_NAME}?wait_for_completion=false" \
  -H 'Content-Type: application/json' \
  -d '{
    "indices": "*",
    "ignore_unavailable": true,
    "include_global_state": false,
    "metadata": {
      "taken_by": "backup_script",
      "taken_because": "scheduled backup"
    }
  }' | jq '.'

echo "Snapshot ${SNAPSHOT_NAME} initiated. Check progress with:"
echo "curl -u ${AUTH} ${BASE_URL}/_snapshot/${BACKUP_REPO}/${SNAPSHOT_NAME}/_status"