#!/bin/bash

# S3 Keystore Setup Script
ELASTIC_PASSWORD="K4a8ep8sMJMu4YxD"

# HTTP endpoint (no SSL)
ES_HOST="http://100.105.46.41:9200"

# S3 Credentials (from .env file)
S3_ACCESS_KEY="1CN27J342DG8VEPIOAUH"
S3_SECRET_KEY="TNnW00nQfqxCxzhp572PyC3U7vjA6vbVlCIRdOYP"

echo "🔐 Setting up S3 credentials in Elasticsearch keystore..."
echo "🌐 Endpoint: $ES_HOST"

# Wait for Elasticsearch to be ready
echo "⏳ Waiting for Elasticsearch cluster to be ready..."
retry_count=0
max_retries=30

until curl -s -u "elastic:${ELASTIC_PASSWORD}" "$ES_HOST/_cluster/health?wait_for_status=yellow&timeout=10s" > /dev/null 2>&1; do
  retry_count=$((retry_count + 1))
  if [ $retry_count -eq $max_retries ]; then
    echo "❌ Failed to connect to Elasticsearch after $max_retries attempts"
    echo "🔍 Checking cluster status..."
    docker compose ps
    exit 1
  fi
  echo "   Attempt $retry_count/$max_retries - Waiting for Elasticsearch..."
  sleep 10
done

echo "✅ Elasticsearch cluster is ready!"

# Setup S3 keystore on each node
NODES=("es-master" "es-data01" "es-coord" "es-data02")

for NODE in "${NODES[@]}"; do
  echo "🔑 Setting up S3 keystore for $NODE..."
  
  # Add S3 access key
  echo "$S3_ACCESS_KEY" | docker exec -i $NODE /usr/share/elasticsearch/bin/elasticsearch-keystore add --stdin s3.client.default.access_key
  
  # Add S3 secret key  
  echo "$S3_SECRET_KEY" | docker exec -i $NODE /usr/share/elasticsearch/bin/elasticsearch-keystore add --stdin s3.client.default.secret_key
  
  echo "   ✅ S3 keystore configured for $NODE"
done

echo ""
echo "🔄 Reloading secure settings on all nodes..."
curl -s -u "elastic:${ELASTIC_PASSWORD}" -X POST "$ES_HOST/_nodes/reload_secure_settings"

echo ""

echo "🎉 S3 keystore setup completed successfully!"
echo ""
echo "🔗 Cluster Information:"
echo "   URL: $ES_HOST"
echo "   Username: elastic"
echo "   Password: ${ELASTIC_PASSWORD}"
echo ""
echo "📦 S3 Repository Configuration:"
echo "   Endpoint: sgp2.vultrobjects.com" 
echo "   Bucket: es-snapshots-prod"
echo "   Region: SGP"
echo ""
echo "🧪 Test S3 access by registering repository..."