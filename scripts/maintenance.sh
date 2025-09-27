#!/bin/bash

# Maintenance script untuk Elasticsearch production cluster
source .env

BASE_URL="http://100.105.46.41:9200"
AUTH="elastic:${ELASTIC_PASSWORD}"

echo "=== Elasticsearch Maintenance Script ==="
echo "Timestamp: $(date)"

# Function untuk setup ILM policy
setup_ilm() {
    echo "Setting up Index Lifecycle Management policies..."
    
    # Create ILM policy
    curl -s -u "${AUTH}" -X PUT "${BASE_URL}/_ilm/policy/production-data-policy" \
      -H 'Content-Type: application/json' \
      -d '{
        "policy": {
          "phases": {
            "hot": {
              "min_age": "0ms",
              "actions": {
                "rollover": {
                  "max_size": "50gb",
                  "max_age": "7d",
                  "max_docs": 100000000
                },
                "set_priority": {
                  "priority": 100
                }
              }
            },
            "warm": {
              "min_age": "30d",
              "actions": {
                "allocate": {
                  "number_of_replicas": 0,
                  "require": {
                    "data": "warm"
                  }
                },
                "forcemerge": {
                  "max_num_segments": 1
                },
                "set_priority": {
                  "priority": 50
                }
              }
            },
            "cold": {
              "min_age": "90d",
              "actions": {
                "allocate": {
                  "number_of_replicas": 0,
                  "require": {
                    "data": "cold"
                  }
                },
                "set_priority": {
                  "priority": 0
                }
              }
            },
            "delete": {
              "min_age": "365d",
              "actions": {
                "delete": {}
              }
            }
          }
        }
      }' | jq '.'
    
    # Create index template
    curl -s -u "${AUTH}" -X PUT "${BASE_URL}/_index_template/production-template" \
      -H 'Content-Type: application/json' \
      -d '{
        "index_patterns": ["logs-*", "metrics-*", "data-*"],
        "template": {
          "settings": {
            "number_of_shards": 3,
            "number_of_replicas": 1,
            "index.lifecycle.name": "production-data-policy",
            "index.lifecycle.rollover_alias": "data-alias",
            "refresh_interval": "30s",
            "index.codec": "best_compression",
            "index.merge.scheduler.max_thread_count": 1
          },
          "mappings": {
            "properties": {
              "@timestamp": {
                "type": "date"
              },
              "message": {
                "type": "text",
                "analyzer": "standard"
              }
            }
          }
        }
      }' | jq '.'
    
    echo "ILM policies and templates created successfully!"
}

# Function untuk optimize indices
optimize_indices() {
    echo "Optimizing indices..."
    
    # Force merge old indices (older than 7 days)
    OLD_INDICES=$(curl -s -u "${AUTH}" "${BASE_URL}/_cat/indices?h=index&s=creation.date" | grep -E "($(date -d '7 days ago' +%Y.%m.%d))" | head -5)
    
    for index in $OLD_INDICES; do
        if [ ! -z "$index" ]; then
            echo "Force merging index: $index"
            curl -s -u "${AUTH}" -X POST "${BASE_URL}/${index}/_forcemerge?max_num_segments=1&wait_for_completion=false" | jq '.'
        fi
    done
}

# Function untuk cleanup old indices
cleanup_old_indices() {
    echo "Cleaning up old indices (older than 1 year)..."
    
    # Delete indices older than 1 year
    OLD_DATE=$(date -d '365 days ago' +%Y.%m.%d)
    curl -s -u "${AUTH}" -X DELETE "${BASE_URL}/*${OLD_DATE}*" | jq '.'
}

# Function untuk rebalance shards
rebalance_shards() {
    echo "Rebalancing shards..."
    
    # Enable shard allocation
    curl -s -u "${AUTH}" -X PUT "${BASE_URL}/_cluster/settings" \
      -H 'Content-Type: application/json' \
      -d '{
        "persistent": {
          "cluster.routing.allocation.enable": "all",
          "cluster.routing.rebalance.enable": "all"
        }
      }' | jq '.'
}

# Main menu
case "$1" in
    "setup-ilm")
        setup_ilm
        ;;
    "optimize")
        optimize_indices
        ;;
    "cleanup")
        cleanup_old_indices
        ;;
    "rebalance")
        rebalance_shards
        ;;
    "all")
        setup_ilm
        sleep 5
        optimize_indices
        sleep 5
        rebalance_shards
        ;;
    *)
        echo "Usage: $0 {setup-ilm|optimize|cleanup|rebalance|all}"
        echo ""
        echo "Commands:"
        echo "  setup-ilm  - Setup Index Lifecycle Management policies"
        echo "  optimize   - Force merge old indices"
        echo "  cleanup    - Delete indices older than 1 year"
        echo "  rebalance  - Rebalance cluster shards"
        echo "  all        - Run all maintenance tasks"
        exit 1
        ;;
esac