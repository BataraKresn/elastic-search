# Elasticsearch Production Cluster

Production-ready Elasticsearch cluster yang dioptimalkan untuk:
- **CPU**: 12 Core
- **RAM**: 32GB 
- **Storage**: 800GB+ dengan pembagian `/data` dan `/`
- **Security**: Authentication dan SSL transport enabled

## Arsitektur Cluster

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         Elasticsearch Cluster                          │
├─────────────────┬─────────────────┬─────────────────────────────────────┤
│   Master Node   │  Coordinating   │            Data Nodes               │
│   (es-master)   │   Node          │                                     │
│                 │  (es-coord)     │  ┌─────────┬─────────┬─────────────┤
│   Memory: 4GB   │                 │  │ Primary │ Primary │  Secondary  │
│   Storage: /    │  Memory: 2GB    │  │  Data   │  Data   │    Data     │
│   Port: 9200    │                 │  │ (Hot)   │ (Hot)   │   (Warm)    │
│                 │                 │  │         │         │             │
│                 │                 │  │es-data01│es-data02│             │
│                 │                 │  │ 6GB RAM │ 6GB RAM │             │
│                 │                 │  │/data vol│  / vol  │             │
│                 │                 │  │ 835GB   │ 400GB   │             │
└─────────────────┴─────────────────┴─────────────────────────────────────┘
```

### **Node Configuration:**
- **es-master**: Master node only, cluster management
- **es-coord**: Coordinating node, query routing dan aggregation
- **es-data01**: Primary data node dengan high-performance storage (/data)
- **es-data02**: Secondary data node dengan root storage (/) - *Optional scaling node*

## Fitur Production

### 1. **Memory-Optimized 3-Node Architecture**
- **Master Node (es-master)**: 4GB heap - Cluster management dan metadata
- **Data Node (es-data01)**: 6GB heap - Primary data storage dan indexing
- **Coordinator Node (es-coord)**: 2GB heap - Query coordination dan load balancing
- **Total Memory Usage**: ~13.8GB dari 32GB available (efisien untuk 16GB target)

### 2. **Node Roles Explained**
- **Master (him)**: Cluster management, node discovery, shard allocation decisions
- **Data (cw)**: Data storage, indexing, search operations
- **Coordinator (cdfhilmrstw)**: Client requests, query coordination, aggregations

### 3. **Security & Network**
- **Tailscale-only Access**: Hanya IP 100.105.46.41 yang bisa akses
- **Firewall Protection**: UFW rules untuk port 9200/9300
- **Docker Network Isolation**: Internal communication via elasticsearch-network

### 4. **Performance Optimizations**
- **CPU**: Thread pools untuk 12-core processor
- **Memory**: Circuit breakers dan cache optimization
- **Storage**: Hot/warm data separation dengan disk watermarks
- **Recovery**: Optimized shard recovery dan replication

## Cluster Architecture Patterns

### **Pattern Comparison: Master Gateway vs Dedicated Coordinating Nodes**

Elasticsearch cluster dapat dikonfigurasi dalam berbagai pola arsitektur. Berikut perbandingan antara dua pattern utama:

#### **Pattern A: Master as Gateway** (Setup Saat Ini)
![Master as Gateway Architecture](images/ES-Pattern_A_MasterasGateway(Setup&#32;Anda&#32;Saat&#32;Ini).png)

**Karakteristik:**
- **Single Entry Point**: Semua client requests masuk melalui es-master
- **Mixed Responsibilities**: Master node menangani cluster management + client requests
- **Port Exposure**: Hanya es-master:9200 yang exposed ke external network

**Keuntungan:**
- ✅ **Simplified Network**: Hanya satu endpoint external
- ✅ **Reduced Attack Surface**: Minimal port exposure
- ✅ **Easy Management**: Centralized access control
- ✅ **Simple Setup**: Minimal network configuration

**Potensi Masalah:**
- ⚠️ **Master Overload**: Handle client requests + cluster management
- ⚠️ **Single Point of Failure**: Jika master down, tidak ada akses external
- ⚠️ **Performance Bottleneck**: Master menjadi bottleneck untuk semua requests
- ⚠️ **Mixed Responsibilities**: Tidak sesuai best practice separation of concerns

#### **Pattern B: Dedicated Coordinating Nodes** (Best Practice)
![Dedicated Coordinating Nodes Architecture](images/ES-Pattern_B_DedicatedCoordinatingNodes(Best&#32;Practice).png)

**Karakteristik:**
- **Separated Responsibilities**: Master fokus cluster mgmt, coord nodes handle client requests
- **Multiple Entry Points**: Load balancer distribute traffic ke multiple coord nodes
- **Port Isolation**: Master hanya internal (port 9300), coord nodes exposed (port 9200)

**Keuntungan:**
- ✅ **High Availability**: Multiple entry points, tidak ada SPOF
- ✅ **Better Performance**: Master dedicated untuk cluster management
- ✅ **Horizontal Scaling**: Coord nodes dapat di-scale independent
- ✅ **Load Distribution**: Traffic terdistribusi across multiple coords
- ✅ **Separation of Concerns**: Each node type has specific role

**Considerations:**
- ⚠️ **Complex Setup**: Membutuhkan load balancer dan multiple endpoints
- ⚠️ **More Exposed Ports**: Multiple coord nodes perlu exposed

### **Request Flow Comparison**
![Request Handling Flow Comparison](images/ES-ComparisonFlow-RequestHandling.png)

**Pattern A Flow:**
```
Client → Master (port 9200) → Data Nodes → Master → Client
         ↓
    Cluster Management Tasks
```

**Pattern B Flow:**
```
Client → Load Balancer → Coord Nodes (port 9200) → Data Nodes → Coord → Client
                                                      ↑
                              Master (port 9300) → Data Nodes (cluster mgmt only)
```

### **Architecture Benefits Analysis**
![Architecture Benefits Comparison](images/ES-ArchitectureBenefitsComparison.png)

### **Cluster Management Responsibilities**

#### **Master Node "Management Only" Tasks:**
Ketika menggunakan Pattern B, master node fokus hanya pada:

1. **Cluster State Coordination**
   ```json
   {
     "cluster_name": "pertamina-cluster",
     "nodes": { "es-master01": {"roles": ["master"]} },
     "indices": { "mypertamina_transactions": {"shards": {...}} }
   }
   ```

2. **Shard Allocation Decisions**
   - Primary/replica assignments
   - Node failure recovery
   - Disk watermark management
   - Rebalancing operations

3. **Node Health Monitoring**
   - Ping/pong health checks
   - Resource utilization tracking
   - Split-brain prevention
   - Quorum management

#### **What Master DOESN'T Handle (Pattern B):**
- ❌ Client HTTP requests
- ❌ Query execution
- ❌ Result aggregation
- ❌ Bulk operations processing

### **Recommended Migration Path**

Untuk cluster production, pertimbangkan migration dari Pattern A ke Pattern B:

1. **Phase 1**: Evaluate current load dan performance
2. **Phase 2**: Setup additional coord nodes dengan proper load balancing
3. **Phase 3**: Migrate client applications ke coord endpoints
4. **Phase 4**: Isolate master node (internal only access)

**Migration Benefits:**
- Improved cluster stability
- Better performance isolation
- Enhanced scalability options
- Production-grade high availability

### **Current Setup Assessment**

**Setup saat ini menggunakan Pattern A** dengan karakteristik:
- es-master:9200 sebagai gateway external
- Mixed responsibilities pada master node
- Cocok untuk development/testing environment
- Untuk production scale, consider Pattern B migration

## Quick Start

### 1. Setup Environment
```bash
# Clone/setup project
cd /data/elastic-search

# Run setup script
chmod +x setup.sh
./setup.sh
```

### 2. Start Base Cluster (3 nodes)
```bash
# Start core cluster (master, data01, coord)
docker-compose up -d es-master es-data01 es-coord

# Check cluster health
curl -u elastic:$ELASTIC_PASSWORD http://100.105.46.41:9200/_cluster/health
```

### 3. Configure Security
```bash
# Setup passwords and users (dilakukan otomatis)
./scripts/setup-passwords.sh
```

### 4. Add Additional Data Node (Optional)
```bash
# Add es-data02 for additional 400GB storage
docker-compose up -d es-data02

# Verify all nodes joined
curl -u elastic:$ELASTIC_PASSWORD http://100.105.46.41:9200/_cat/nodes?v
```

## SSL Certificate Management

### Certificate Authority (CA) Setup
```bash
# CA sudah dibuat, lokasi:
/data/elastic-search/config/ca/ca.crt
/data/elastic-search/config/ca/ca.key
```

### Creating SSL Certificates for New Nodes

#### **Step-by-Step Certificate Creation:**

**1. Create certificate directory:**
```bash
mkdir -p /data/elastic-search/config/es-NODE_NAME
```

**2. Generate private key:**
```bash
cd /data/elastic-search/config
openssl genrsa -out es-NODE_NAME/es-NODE_NAME.key 2048
```

**3. Create certificate signing request:**
```bash
openssl req -new -key es-NODE_NAME/es-NODE_NAME.key \
    -out es-NODE_NAME/es-NODE_NAME.csr \
    -subj "/CN=es-NODE_NAME"
```

**4. Sign certificate with CA:**
```bash
openssl x509 -req -in es-NODE_NAME/es-NODE_NAME.csr \
    -CA ca/ca.crt -CAkey ca/ca.key \
    -out es-NODE_NAME/es-NODE_NAME.crt \
    -days 365 -CAcreateserial
```

#### **Example: Creating es-data02 Certificates**
```bash
# Create directory
mkdir -p /data/elastic-search/config/es-data02

# Generate key
cd /data/elastic-search/config
openssl genrsa -out es-data02/es-data02.key 2048

# Create CSR
openssl req -new -key es-data02/es-data02.key \
    -out es-data02/es-data02.csr \
    -subj "/CN=es-data02"

# Sign certificate
openssl x509 -req -in es-data02/es-data02.csr \
    -CA ca/ca.crt -CAkey ca/ca.key \
    -out es-data02/es-data02.crt \
    -days 365 -CAcreateserial

# Verify certificate
openssl x509 -in es-data02/es-data02.crt -text -noout | grep "Subject:"
```

## Node Management

### Adding New Data Node (es-data02)

#### **Prerequisites:**
```bash
# Check available disk space
df -h /
# Should show > 400GB available

# Check current cluster status  
curl -u elastic:$ELASTIC_PASSWORD http://100.105.46.41:9200/_cluster/health
```

#### **Step 1: Create SSL Certificates**
```bash
# Follow SSL Certificate Management steps above
# Or use the automated script:
./scripts/generate-certs.sh es-data02
```

#### **Step 2: Create Data Directory**
```bash
# Create data directory with proper permissions
mkdir -p /var/lib/elasticsearch/esdata-data02
chmod 700 /var/lib/elasticsearch/esdata-data02
chown 1000:1000 /var/lib/elasticsearch/esdata-data02
```

#### **Step 3: Update docker-compose.yml**
*Configuration already added in docker-compose.yml - es-data02 service*

#### **Step 4: Start New Node**
```bash
# Start only the new node (hot-add)
docker-compose up -d es-data02
```

#### **Step 5: Verify Node Addition**
```bash
# Check all nodes
curl -u elastic:$ELASTIC_PASSWORD 'http://100.105.46.41:9200/_cat/nodes?v'

# Check cluster health
curl -u elastic:$ELASTIC_PASSWORD 'http://100.105.46.41:9200/_cluster/health?pretty'

# Check shard allocation
curl -u elastic:$ELASTIC_PASSWORD 'http://100.105.46.41:9200/_cat/shards?v'

# Monitor shard rebalancing
curl -u elastic:$ELASTIC_PASSWORD 'http://100.105.46.41:9200/_cat/recovery?v&active_only'
```

### Shard Allocation Control

#### **Force Allocation to Specific Node:**
```bash
# Direct shards to es-data02 only
curl -X PUT "http://100.105.46.41:9200/INDEX_NAME/_settings" \
    -H "Content-Type: application/json" \
    -u elastic:$ELASTIC_PASSWORD \
    -d '{
        "index.routing.allocation.include._name": "es-data02"
    }'

# Remove allocation restrictions
curl -X PUT "http://100.105.46.41:9200/INDEX_NAME/_settings" \
    -H "Content-Type: application/json" \
    -u elastic:$ELASTIC_PASSWORD \
    -d '{
        "index.routing.allocation.include._name": null
    }'
```

#### **Restore to Specific Node:**
```bash
# Example: Restore snapshot to es-data02
curl -X POST "http://100.105.46.41:9200/_snapshot/REPO_NAME/SNAPSHOT_NAME/_restore" \
    -H "Content-Type: application/json" \
    -u elastic:$ELASTIC_PASSWORD \
    -d '{
        "indices": "index_name",
        "index_settings": {
            "index.routing.allocation.include._name": "es-data02"
        }
    }'
```

### **Shard Load Balancing & Management**

#### **Problem: All Shards on Single Node (Single Point of Failure)**

Ketika semua primary shards berada di satu node, ini menciptakan:
- **Single Point of Failure**: Jika node down, seluruh index tidak tersedia
- **Resource Imbalance**: Satu node overloaded, yang lain underutilized
- **Disk Space Issues**: Node penuh tidak bisa menerima replica baru

**Example Case - mypertamina_transactions:**
```bash
# Before rebalancing - All shards on es-data01
index                    shard prirep state     docs   store ip         node
mypertamina_transactions 0     p      STARTED 384614 564.7mb 172.18.0.2 es-data01
mypertamina_transactions 1     p      STARTED 383712 558.3mb 172.18.0.2 es-data01
mypertamina_transactions 2     p      STARTED 384084 559.6mb 172.18.0.2 es-data01
```

#### **Solution: Manual Shard Relocation**

**Step 1: Check Disk Allocation**
```bash
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/allocation?v"
# Output example:
# es-data01: 86% full (near high watermark 90%)
# es-data02: 57% full (plenty of space)
```

**Step 2: Move Primary Shards to Balance Load**
```bash
# Move shard 1 from es-data01 to es-data02
curl -u elastic:$ELASTIC_PASSWORD \
  -X POST "http://100.105.46.41:9200/_cluster/reroute" \
  -H 'Content-Type: application/json' \
  -d '{
    "commands": [
      {
        "move": {
          "index": "mypertamina_transactions",
          "shard": 1,
          "from_node": "es-data01", 
          "to_node": "es-data02"
        }
      }
    ]
  }'

# Move shard 2 for better distribution
curl -u elastic:$ELASTIC_PASSWORD \
  -X POST "http://100.105.46.41:9200/_cluster/reroute" \
  -H 'Content-Type: application/json' \
  -d '{
    "commands": [
      {
        "move": {
          "index": "mypertamina_transactions",
          "shard": 2,
          "from_node": "es-data01",
          "to_node": "es-data02"
        }
      }
    ]
  }'
```

**Step 3: Monitor Relocation Progress**
```bash
# Check active relocations
curl -u elastic:$ELASTIC_PASSWORD \
  "http://100.105.46.41:9200/_cat/recovery/mypertamina_transactions?active_only&v"

# Check final shard distribution
curl -u elastic:$ELASTIC_PASSWORD \
  "http://100.105.46.41:9200/_cat/shards/mypertamina_transactions?v"
```

**Result - Balanced Distribution:**
```bash
# After rebalancing - Load distributed
index                    shard prirep state     docs   store ip         node
mypertamina_transactions 0     p      STARTED 444484 662.3mb 172.18.0.2 es-data01
mypertamina_transactions 1     p      STARTED 444811 657.2mb 172.18.0.4 es-data02  
mypertamina_transactions 2     p      STARTED 444885 657.1mb 172.18.0.4 es-data02
```

#### **Why Manual Relocation vs Adding Replicas?**

**Replica Addition Problem:**
```bash
# This would FAIL on disk-full node
curl -X PUT "http://100.105.46.41:9200/mypertamina_transactions/_settings" \
  -H 'Content-Type: application/json' \
  -d '{ "index": { "number_of_replicas": 1 } }'
# Error: es-data01 at 86% would reject replicas (high watermark: 90%)
```

**Manual Relocation Benefits:**
- ✅ **Zero Downtime**: Hot relocation without service interruption
- ✅ **Better Resource Utilization**: Use available space on underutilized nodes
- ✅ **Maintains Availability**: Data accessible during entire process
- ✅ **Solves Disk Space Issues**: Moves data from full to available nodes

#### **Monitoring Commands**

**Cluster Health & Allocation:**
```bash
# Overall cluster health
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cluster/health?pretty"

# Disk usage per node  
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/allocation?v"

# Shard distribution
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/shards?v&s=index"

# Active recoveries/relocations
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/recovery?active_only&v"
```

**Specific Index Analysis:**
```bash
# Index-specific shard info
curl -u elastic:$ELASTIC_PASSWORD \
  "http://100.105.46.41:9200/_cat/shards/INDEX_NAME?v"

# Index settings and allocation rules
curl -u elastic:$ELASTIC_PASSWORD \
  "http://100.105.46.41:9200/INDEX_NAME/_settings?pretty"
```

### **S3 Restore Scripts Usage**

#### **SOURCE2 Restore (Specific Indices):**
```bash
# Restore indihome, bsi, malindoair from SOURCE2
./scripts/restore-from-s3-source2.sh

# Check available indices only
./scripts/restore-from-s3-source2.sh --list-indices

# Check cluster status
./scripts/restore-from-s3-source2.sh --status
```

#### **SOURCE3 Restore (Specific Indices):**
```bash
# Restore 9 specific indices from SOURCE3
./scripts/restore-from-s3-source3.sh

# List target indices
./scripts/restore-from-s3-source3.sh --list-indices
```

#### **General S3 Restore (All Sources):**
```bash
# Interactive restore with source selection
./scripts/restore-from-s3.sh
```

## Access Information

### Access Information
- **URL**: `http://100.105.46.41:9200` (Tailscale only)
- **Authentication**: Username: `elastic`, Password: `K4a8ep8sMJMu4YxD`
- **Network Security**: Cluster menggunakan SSL transport + HTTP basic auth
- **Access**: Tailscale network isolation + UFW firewall

### Security Notice
Cluster hanya dapat diakses dari IP Tailscale: **100.105.46.41**

### Example Usage
```bash
# Cluster health
curl http://100.105.46.41:9200/_cluster/health?pretty

# List indices
curl http://100.105.46.41:9200/_cat/indices?v

# Create index dengan mapping
curl -X PUT http://100.105.46.41:9200/my-index \
  -H "Content-Type: application/json" \
  -d '{
    "settings": {
      "number_of_shards": 3,
      "number_of_replicas": 1
    },
    "mappings": {
      "properties": {
        "timestamp": {"type": "date"},
        "message": {"type": "text"}
      }
    }
  }'

# Index document
curl -X POST http://100.105.46.41:9200/my-index/_doc \
  -H "Content-Type: application/json" \
  -d '{"message": "Hello World", "@timestamp": "2025-09-23T10:00:00Z"}'

# Search documents
curl http://100.105.46.41:9200/my-index/_search?pretty
```

## Storage Layout

### Data Directories
```
/data/esdata-hot01     # Hot tier node 1 (high-performance storage)
/data/esdata-hot02     # Hot tier node 2 (high-performance storage)
/esdata-master         # Master node (system disk)
/esdata-warm01         # Warm tier (slower storage)
/esdata-cold01         # Cold tier (archive storage)
```

### Configuration Files
```
config/
├── elasticsearch.yml      # Main configuration
├── elastic-certificates.p12  # SSL certificates
├── ilm-policy.json       # Index lifecycle policies
└── instances.yml         # Certificate instances
```

## Monitoring & CLI Commands

### 📊 Node Status Monitoring

#### **Node Overview (seperti output yang Anda lihat):**
```bash
# Lihat semua node dengan metrics lengkap
curl http://100.105.46.41:9200/_cat/nodes?v&h=name,node.role,heap.percent,ram.percent,cpu,load_1m,disk.used_percent

# Output example:
# name      role        heap.percent ram.percent cpu load_1m disk.used_percent
# es-master him                    9          52   2    3.15              5.09
# es-data01 cw                     4          52   2    3.15              5.09  
# es-coord  cdfhilmrstw           17          52   2    3.15              6.01
```

#### **Penjelasan Kolom Monitoring:**

| Kolom | Penjelasan | Nilai Normal |
|-------|------------|--------------|
| **name** | Nama node dalam cluster | es-master, es-data01, es-coord |
| **role** | Peran node (him=master, cw=data, cdfhilmrstw=coord) | Sesuai konfigurasi |
| **heap.percent** | Penggunaan JVM heap memory (%) | < 85% (optimal < 75%) |
| **ram.percent** | Penggunaan RAM total sistem (%) | < 90% |
| **cpu** | CPU usage saat ini (%) | < 80% untuk production |
| **load_1m** | System load average 1 menit | < jumlah CPU cores |
| **disk.used_percent** | Penggunaan disk (%) | < 85% (warning > 90%) |

#### **Node Roles Explained:**
- **`him`** (Master): **h**ot, **i**ngest, **m**aster - Cluster management
- **`cw`** (Data): **c**old, **w**arm - Data storage dan indexing  
- **`cdfhilmrstw`** (Coordinator): Semua roles - Query coordination

### 🔧 Essential CLI Commands

#### **1. Cluster Health & Status**
```bash
# Health overview
curl http://100.105.46.41:9200/_cluster/health?pretty

# Detailed cluster stats
curl http://100.105.46.41:9200/_cluster/stats?pretty

# Node information
curl http://100.105.46.41:9200/_cat/nodes?v

# Shard allocation
curl http://100.105.46.41:9200/_cat/shards?v
```

#### **2. Performance Monitoring**
```bash
# Memory usage detail
curl http://100.105.46.41:9200/_nodes/stats/jvm?pretty

# CPU dan threads
curl http://100.105.46.41:9200/_nodes/stats/process,thread_pool?pretty

# I/O operations
curl http://100.105.46.41:9200/_nodes/stats/fs,transport?pretty

# Search dan indexing performance
curl http://100.105.46.41:9200/_nodes/stats/indices?pretty
```

#### **3. Index Management**
```bash
# List semua indices dengan size
curl http://100.105.46.41:9200/_cat/indices?v&s=store.size:desc

# Index statistics
curl http://100.105.46.41:9200/_stats?pretty

# Template dan aliases
curl http://100.105.46.41:9200/_cat/templates?v
curl http://100.105.46.41:9200/_cat/aliases?v
```

#### **4. Real-time Monitoring**
```bash
# Monitor heap usage setiap 5 detik
watch -n 5 'curl -s http://100.105.46.41:9200/_cat/nodes?v&h=name,heap.percent,ram.percent'

# Monitor cluster health
watch -n 10 'curl -s http://100.105.46.41:9200/_cluster/health'

# Monitor active searches
curl http://100.105.46.41:9200/_nodes/stats/indices/search?pretty
```

### 🚨 Alert Thresholds

#### **Memory Warnings:**
```bash
# Heap > 75% - Warning
# Heap > 85% - Critical  
curl -s http://100.105.46.41:9200/_cat/nodes?h=name,heap.percent | awk '$2>75{print "WARNING: "$1" heap at "$2"%"}'
```

#### **Disk Space Warnings:**
```bash
# Disk > 85% - Warning
# Disk > 90% - Critical
curl -s http://100.105.46.41:9200/_cat/nodes?h=name,disk.used_percent | awk '$2>85{print "WARNING: "$1" disk at "$2"%"}'
```

#### **Performance Monitoring:**
```bash
# Query latency monitoring
curl http://100.105.46.41:9200/_nodes/stats/indices/search?pretty | grep -E "query_time|query_total"

# Indexing monitoring  
curl http://100.105.46.41:9200/_nodes/stats/indices/indexing?pretty | grep -E "index_time|index_total"
```

### 📈 Monitoring Scripts

#### **Quick Node Status (seperti output Anda):**
```bash
# Simple node overview
./scripts/node-status.sh

# Output:
# name      node.role   heap.percent ram.percent cpu load_1m disk.used_percent
# es-master him                   14          52   0    0.10              5.09
# es-data01 cw                     6          52   0    0.10              5.09
# es-coord  cdfhilmrstw           38          52   0    0.10              6.01
```

#### **Comprehensive Monitoring:**
```bash
# Full cluster monitoring dengan alerts
./scripts/cluster-monitor.sh

# Continuous monitoring (refresh setiap 10 detik)
watch -n 10 './scripts/node-status.sh'

# Output monitoring ke file
./scripts/cluster-monitor.sh >> /var/log/elasticsearch/health.log
```

#### **Docker Container Monitoring:**
```bash
# Container resource usage
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" | grep es-

# Container logs
docker logs es-master --tail=50
docker logs es-data01 --tail=50  
docker logs es-coord --tail=50
```

## Maintenance

### Regular Tasks
```bash
# Setup ILM policies
./scripts/maintenance.sh setup-ilm

# Optimize old indices
./scripts/maintenance.sh optimize

# Clean old data
./scripts/maintenance.sh cleanup

# Rebalance cluster
./scripts/maintenance.sh rebalance

# Run all maintenance
./scripts/maintenance.sh all
```

### Backup Strategy
```bash
# Create backup
./scripts/backup.sh

# Restore from backup
curl -u elastic:$ELASTIC_PASSWORD -X POST \
  "http://localhost:9200/_snapshot/backup_repository/snapshot_name/_restore"
```

## Performance Tuning

### JVM Settings
- **Master**: 2GB heap (low memory usage)
- **Data Nodes**: 8GB heap each (50% of available RAM per node)
- **Coordinating**: 4GB heap (search aggregation)

### Index Settings
- **Shards**: 3 primary shards per index
- **Replicas**: 1 replica for availability
- **Refresh**: 30s interval untuk bulk indexing
- **Compression**: Best compression untuk storage efficiency

### Thread Pool Configuration
- **Search**: 13 threads (cores + 1)
- **Write**: 13 threads (cores + 1)
- **Queue Size**: Optimized untuk high throughput

## Troubleshooting

### Common Issues

1. **High Memory Usage**
   ```bash
   # Check heap usage
   curl -u elastic:$ELASTIC_PASSWORD http://localhost:9200/_nodes/stats/jvm
   ```

2. **Slow Queries**
   ```bash
   # Enable slow query logging
   curl -u elastic:$ELASTIC_PASSWORD -X PUT "http://localhost:9200/_cluster/settings" \
     -H "Content-Type: application/json" \
     -d '{"transient":{"logger.index.search.slowlog.query":"DEBUG"}}'
   ```

3. **Disk Space Issues**
   ```bash
   # Check disk usage
   curl -u elastic:$ELASTIC_PASSWORD http://localhost:9200/_cat/allocation?v
   
   # Force delete old indices
   ./scripts/maintenance.sh cleanup
   ```

4. **Unassigned Shards**
   ```bash
   # Check shard allocation
   curl -u elastic:$ELASTIC_PASSWORD http://localhost:9200/_cluster/allocation/explain
   
   # Retry allocation
   ./scripts/maintenance.sh rebalance
   ```

## Security Configuration

### User Management
- **elastic**: Superuser (full access)
- **kibana_system**: Kibana service user
- **app_user**: Application user

### Network Security
- Internal cluster communication: SSL encrypted
- HTTP API: Password protected
- Firewall: Only port 9200 exposed

## Production Checklist

- [x] Data directories created with proper permissions
- [x] Cluster configuration optimized untuk 12-core CPU
- [x] Memory allocation optimized (16GB dari 32GB available)  
- [x] Network security via Tailscale + UFW firewall
- [x] 3-node architecture (master, data, coordinator)
- [x] Performance tuning untuk 800GB+ data capacity
- [x] Monitoring scripts dan health checks
- [x] Docker container orchestration
- [x] Hot/warm storage configuration

## 📋 Quick Reference

### **Most Used Commands:**
```bash
# Node status monitoring (recommended untuk daily check)
./scripts/node-status.sh

# Cluster health with authentication
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cluster/health?pretty

# All indices
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cat/indices?v

# Node performance  
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cat/nodes?v

# Container status
docker ps | grep es-
docker stats --no-stream | grep es-
```

### **Node Management Scripts:**
```bash
# Generate SSL certificate for new node
./scripts/generate-node-cert.sh NODE_NAME

# Add data node automatically (complete process)
./scripts/add-data-node.sh NODE_NAME [STORAGE_PATH]

# Example: Add es-data02 with default storage
./scripts/add-data-node.sh es-data02

# Example: Add es-data03 with custom storage path
./scripts/add-data-node.sh es-data03 /data/esdata-data03
```

### **Emergency Commands:**
```bash
# Restart entire cluster
docker compose restart

# Restart specific node
docker compose restart es-data02

# Check logs for specific node
docker logs es-master --tail=50
docker logs es-data01 --tail=50
docker logs es-data02 --tail=50

# Force cluster recovery
curl -X PUT http://100.105.46.41:9200/_cluster/settings \
  -H "Content-Type: application/json" \
  -u elastic:K4a8ep8sMJMu4YxD \
  -d '{"persistent":{"cluster.routing.allocation.enable":"all"}}'

# Clear memory pressure
curl -X POST http://100.105.46.41:9200/_cache/clear \
  -u elastic:K4a8ep8sMJMu4YxD

# Remove node from cluster (emergency)
curl -X POST http://100.105.46.41:9200/_cluster/voting_config_exclusions/NODE_NAME \
  -u elastic:K4a8ep8sMJMu4YxD
```

### **Performance Monitoring:**
```bash
# Memory pressure check
curl -s -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cat/nodes?h=name,heap.percent | awk '$2>75{print $1" - HIGH HEAP: "$2"%"}'

# Disk space check per node
curl -s -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cat/allocation?v

# Check data distribution across nodes
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_cat/nodes?v&h=name,disk.used,disk.avail,disk.used_percent

# Active queries
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_tasks?actions=*search*&detailed

# Index performance per node
curl -u elastic:K4a8ep8sMJMu4YxD http://100.105.46.41:9200/_stats/indexing,search?pretty

# Shard allocation status
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards?v&s=index'

# Check unassigned shards
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards?v' | grep UNASSIGNED
```

### **Node-Specific Monitoring:**
```bash
# Monitor es-data02 specifically
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes?v' | grep es-data02

# Check es-data02 shard count
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/shards?v' | grep es-data02 | wc -l

# es-data02 disk usage
du -sh /var/lib/elasticsearch/esdata-data02

# Container resource usage
docker stats --no-stream es-data02
```

### **Cluster Rebalancing Monitoring:**
```bash
# Monitor active recoveries
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/recovery?v&active_only'

# Check cluster settings
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cluster/settings?pretty'

# Monitor pending tasks
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cluster/pending_tasks?pretty'
```

## � Troubleshooting

### **Common Issues:**

#### **1. Node Not Joining Cluster**
```bash
# Check node discovery
docker logs es-data02 | grep -i "discovery\|master"

# Verify network connectivity
docker exec es-data02 ping es-master

# Check certificate issues
docker logs es-data02 | grep -i "ssl\|certificate\|handshake"
```

#### **2. Shard Allocation Issues**
```bash
# Check allocation explain
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cluster/allocation/explain?pretty'

# Enable all allocations
curl -X PUT http://100.105.46.41:9200/_cluster/settings \
  -H "Content-Type: application/json" \
  -u elastic:K4a8ep8sMJMu4YxD \
  -d '{"persistent":{"cluster.routing.allocation.enable":"all"}}'

# Retry failed shards
curl -X POST http://100.105.46.41:9200/_cluster/reroute?retry_failed \
  -u elastic:K4a8ep8sMJMu4YxD
```

#### **3. Disk Space Issues**
```bash
# Check watermark settings
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cluster/settings?include_defaults&pretty' | grep watermark

# Temporary increase disk watermark
curl -X PUT http://100.105.46.41:9200/_cluster/settings \
  -H "Content-Type: application/json" \
  -u elastic:K4a8ep8sMJMu4YxD \
  -d '{
    "persistent": {
      "cluster.routing.allocation.disk.watermark.low": "95%",
      "cluster.routing.allocation.disk.watermark.high": "98%"
    }
  }'
```

#### **4. Memory Issues**
```bash
# Check heap usage
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_cat/nodes?v&h=name,heap.percent,heap.current,heap.max,ram.percent'

# Clear field data cache
curl -X POST http://100.105.46.41:9200/_cache/clear?fielddata=true \
  -u elastic:K4a8ep8sMJMu4YxD

# Check circuit breaker status
curl -u elastic:K4a8ep8sMJMu4YxD 'http://100.105.46.41:9200/_nodes/stats/breaker?pretty'
```

### **Best Practices:**

#### **1. Before Adding New Node:**
- Ensure sufficient disk space (> 400GB for es-data02)
- Check cluster health is GREEN
- Verify network connectivity
- Create proper SSL certificates

#### **2. After Adding New Node:**
- Monitor shard rebalancing progress
- Check cluster health status
- Verify data distribution
- Monitor performance impact

#### **3. Maintenance:**
- Regular backup via S3 snapshots
- Monitor disk watermarks
- Check log files for errors
- Update cluster settings as needed

## 📊 Cluster Specifications

### **Current Setup:**
- **Total Nodes**: 4 (1 master, 1 coordinator, 2 data)
- **Total Memory**: ~20GB allocated
- **Total Storage**: ~1.2TB (835GB + 400GB)
- **Availability**: High availability with shard replication
- **Security**: SSL transport + HTTP authentication

### **Scalability:**
- **Horizontal**: Easy addition of more data nodes
- **Vertical**: Memory/CPU can be adjusted per node
- **Storage**: Additional volumes can be mounted
- **Geographic**: Multi-AZ deployment ready

## � Troubleshooting & Common Issues

### **Common Issues & Solutions**

#### **1. All Shards on Single Node (Single Point of Failure)**
**Problem:** Multiple primary shards concentrated on one data node
```bash
# Symptoms
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/shards/INDEX_NAME?v"
# Shows all shards on same node (es-data01 or es-data02)
```

**Solution:** Manual shard relocation for load balancing
```bash
# Move specific shard to different node
curl -u elastic:$ELASTIC_PASSWORD -X POST "http://100.105.46.41:9200/_cluster/reroute" \
  -H 'Content-Type: application/json' \
  -d '{
    "commands": [{
      "move": {
        "index": "INDEX_NAME",
        "shard": SHARD_NUMBER,
        "from_node": "SOURCE_NODE",
        "to_node": "TARGET_NODE"
      }
    }]
  }'
```

#### **2. Disk Space Near Watermark (Cannot Allocate Replicas)**
**Problem:** Node at 85%+ disk usage, refusing new shard allocations
```bash
# Check disk usage
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/allocation?v"
# Shows node at 85%+ usage
```

**Solutions:**
```bash
# Option A: Relocate shards to free up space
# (Use shard relocation commands above)

# Option B: Temporarily adjust watermark settings (emergency only)
curl -u elastic:$ELASTIC_PASSWORD -X PUT "http://100.105.46.41:9200/_cluster/settings" \
  -H 'Content-Type: application/json' \
  -d '{
    "transient": {
      "cluster.routing.allocation.disk.watermark.low": "95%",
      "cluster.routing.allocation.disk.watermark.high": "97%"
    }
  }'

# Option C: Add more storage/nodes
docker-compose up -d es-data02
```

#### **3. Master Node Overloaded (Pattern A Issue)**
**Problem:** es-master handling both cluster mgmt + client requests
```bash
# Symptoms: High CPU/memory on master node
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_nodes/stats"
```

**Solution:** Migrate to Pattern B (dedicated coord nodes)
```bash
# Step 1: Setup load balancer to coord nodes
# Step 2: Update client applications to use coord endpoints
# Step 3: Isolate master to internal-only access

# Example coord endpoint access
curl -u elastic:$ELASTIC_PASSWORD "http://COORD_NODE_IP:9200/_cluster/health"
```

#### **4. Cluster Yellow Status (Unassigned Shards)**
**Problem:** Shards cannot be allocated due to allocation rules or resources
```bash
# Check cluster health
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cluster/health?pretty"

# Check unassigned shards
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/shards?v" | grep UNASSIGNED
```

**Solutions:**
```bash
# Check allocation explanation
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cluster/allocation/explain?pretty"

# Force allocation (if safe)
curl -u elastic:$ELASTIC_PASSWORD -X POST "http://100.105.46.41:9200/_cluster/reroute" \
  -H 'Content-Type: application/json' \
  -d '{
    "commands": [{
      "allocate_replica": {
        "index": "INDEX_NAME",
        "shard": SHARD_NUMBER,
        "node": "TARGET_NODE"
      }
    }]
  }'
```

#### **5. Node Not Joining Cluster**
**Problem:** New node starts but doesn't join cluster
```bash
# Check node discovery
docker logs es-NEW_NODE_NAME

# Common issues:
# - Certificate problems
# - Network connectivity
# - Cluster name mismatch
# - Discovery seed hosts
```

**Solutions:**
```bash
# Verify certificates
openssl x509 -in config/es-NODE/es-NODE.crt -text -noout

# Check network connectivity
docker exec es-master ping es-NEW_NODE

# Verify cluster settings in elasticsearch.yml
grep "cluster.name\|discovery.seed_hosts" config/elasticsearch-*.yml
```

#### **6. SSL Certificate Issues**
**Problem:** SSL transport errors between nodes
```bash
# Symptoms in logs:
# "failed to establish ssl connection"
# "certificate verification failed"
```

**Solutions:**
```bash
# Regenerate certificates for problematic node
./scripts/generate-node-cert.sh NODE_NAME

# Verify certificate chain
openssl verify -CAfile config/ca/ca.crt config/es-NODE/es-NODE.crt

# Restart node with new certificates
docker-compose restart es-NODE_NAME
```

### **Monitoring & Diagnostics Commands**

#### **Cluster Health Overview**
```bash
# Complete cluster status
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cluster/health?pretty"
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/nodes?v&h=name,node.role,heap.percent,ram.percent,cpu,load_1m,disk.used_percent"

# Node-specific stats
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_nodes/stats/jvm,os,fs?pretty"
```

#### **Shard Distribution Analysis**
```bash
# All shards overview
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/shards?v&s=index,shard"

# Index-specific shard info
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/shards/INDEX_NAME?v&h=index,shard,prirep,state,docs,store,node"

# Disk allocation per node
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/allocation?v&h=node,disk.used_percent,disk.used,disk.total,shards"
```

#### **Active Operations Monitoring**
```bash
# Active recoveries/relocations
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/recovery?active_only&v&h=index,stage,files_percent,bytes_percent,time"

# Pending tasks (cluster operations queue)
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/pending_tasks?v"

# Current snapshots
curl -u elastic:$ELASTIC_PASSWORD "http://100.105.46.41:9200/_cat/snapshots/REPO_NAME?v"
```

### **Performance Optimization Tips**

#### **Memory & JVM Optimization**
- Set heap size to 50% of available RAM (tidak lebih dari 32GB)
- Monitor GC frequency dengan `_nodes/stats/jvm`
- Adjust circuit breakers jika sering trigger

#### **Disk & Storage Optimization**
- Maintain disk usage < 80% untuk optimal performance
- Use SSD for hot data nodes when possible
- Implement ILM policies untuk automated data lifecycle

#### **Query Performance**
- Use koordinating nodes untuk heavy aggregation queries
- Implement proper mapping untuk search fields
- Monitor slow queries dengan `_cat/indices?v&s=search.query_time_in_millis:desc`

#### **Cluster Scaling Guidelines**
- Add coord nodes untuk high query load
- Add data nodes untuk storage capacity
- Keep master nodes dedicated (3 nodes untuk production)
- Implement proper load balancing untuk coord nodes

## �📞 Contact & Support

## 📂 Available Scripts

### **Management Scripts:**
- **`setup.sh`**: Initial cluster setup dan configuration
- **`verify-config.sh`**: Verify cluster configuration dan health

### **Security & Certificates:**
- **`scripts/generate-certs.sh`**: Generate CA dan node certificates
- **`scripts/generate-node-cert.sh`**: Generate certificate untuk node baru
- **`scripts/setup-passwords.sh`**: Setup authentication passwords

### **Node Management:**
- **`scripts/add-data-node.sh`**: Automated data node addition
- **`scripts/node-status.sh`**: Comprehensive node status monitoring

### **Monitoring & Maintenance:**
- **`scripts/monitor.sh`**: Real-time cluster monitoring
- **`scripts/cluster-monitor.sh`**: Detailed cluster health checks
- **`scripts/monitor-restore.sh`**: Monitor restore operations

### **Backup & Recovery:**
- **`scripts/backup.sh`**: Create cluster snapshots
- **`scripts/restore-from-s3.sh`**: Restore from S3 snapshots (SOURCE1 & SOURCE2)
- **`scripts/restore-from-s3-source2.sh`**: Restore specific indices from SOURCE2 (indihome, bsi, malindoair)
- **`scripts/restore-from-s3-source3.sh`**: Restore specific indices from SOURCE3 (9 indices)
- **`scripts/maintenance.sh`**: Cluster maintenance operations

### **Security & Firewall:**
- **`scripts/configure-firewall.sh`**: Setup UFW firewall rules

---

**Production-Ready Elasticsearch Cluster** 🚀
- **Capacity**: 1.2TB+ distributed storage
- **Performance**: Optimized untuk 12-core CPU + 32GB memory  
- **Security**: SSL transport + authentication + network isolation
- **Monitoring**: Comprehensive health checks dan metrics
- **Scaling**: Hot-add nodes capability dengan automated scripts
- **Backup**: S3 snapshot integration (Vultr Object Storage)
- **Recovery**: Multiple automated restore scripts untuk berbagai sumber data