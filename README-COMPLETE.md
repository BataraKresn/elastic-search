# 🚀 Elasticsearch Production Cluster - Complete Documentation
## High-Performance, Secure, Auto-Backup Elasticsearch Setup

> **Server**: 100.105.46.41 | **Environment**: Production  
> **Version**: Elasticsearch 8.13.4 | **Last Updated**: September 27, 2025

---

## ⚡ **QUICK START - New Server**

### **One-Command Setup:**
```bash
# Clone and setup everything automatically
git pull && ./new-server-setup.sh
```

### **Manual Setup (Step by Step):**
```bash
# 1. Generate SSL certificates
./scripts/generate-certs.sh

# 2. Start cluster
docker-compose up -d

# 3. Setup S3 credentials  
./scripts/setup-passwords.sh

# 4. Apply ILM policies
./scripts/apply-ilm-policy.sh

# 5. Verify health
./es-helper.sh health
```

---

## 🎯 **DAILY OPERATIONS**

### **Quick Helper (Recommended):**
```bash
./es-helper.sh                    # Show menu
./es-helper.sh health            # Health check
./es-helper.sh nodes             # Node details  
./es-helper.sh backup            # Manual backup
./es-helper.sh snapshots         # List backups
```

### **Direct Scripts:**
```bash
./scripts/daily-health-check.sh  # Daily monitoring
./scripts/node-status.sh         # Detailed status
./scripts/monitor.sh             # Resource monitor
./scripts/backup.sh              # Manual backup
```

---

## 🏗️ **CLUSTER ARCHITECTURE**

### **Node Configuration:**
```
┌─────────────┬──────────┬──────────┬───────────────┐
│    Node     │   Role   │ JVM Heap │ Container RAM │
├─────────────┼──────────┼──────────┼───────────────┤
│ es-master   │ Master   │    3GB   │      5GB      │
│ es-data01   │ Data     │    6GB   │      8GB      │
│ es-data02   │ Data     │    6GB   │      8GB      │  
│ es-coord    │ Coord    │    3GB   │      5GB      │
├─────────────┼──────────┼──────────┼───────────────┤
│   TOTAL     │    -     │   18GB   │     26GB      │
└─────────────┴──────────┴──────────┴───────────────┘
```

### **Key Features:**
- ✅ **SSL Security**: Internal cluster encryption
- ✅ **Memory Optimized**: Conservative 18GB JVM (from 32GB RAM)
- ✅ **Auto Backup**: Monthly S3 snapshots (2nd of month)
- ✅ **ILM Policies**: Smart data lifecycle management
- ✅ **High Availability**: Multi-node resilient setup
- ✅ **Monitoring**: Comprehensive health checks

---

## 💾 **BACKUP SYSTEM**

### **S3 Configuration:**
- **Repository**: `elastic-master`
- **Provider**: Vultr Object Storage
- **Bucket**: `es-snapshots-prod`
- **Path**: `es-master-100.105.46.41-elasticsearch-snapshots/`
- **Schedule**: Monthly (2nd day at 02:00)
- **Retention**: 12 months, minimum 3 snapshots

### **Backup Commands:**
```bash
# Manual backup
./es-helper.sh backup

# List all backups
./es-helper.sh snapshots

# Disaster recovery
./scripts/restore-from-s3-source4.sh
```

---

## 📊 **MONITORING & HEALTH**

### **Daily Health Check:**
```bash
./es-helper.sh health
```

**Sample Output:**
```
📊 Cluster Health: ✅ green | Nodes: 4 | Shards: 100%
💾 Memory Usage: Master 13%, Data01 18%, Data02 26%, Coord 34%
💿 Disk Usage: / 2% used, /data 1% used
📦 Latest Backup: SUCCESS (2025-09-27)
📅 Next Backup: 2025-10-02 02:00:00
```

### **Performance Monitoring:**
```bash
./es-helper.sh nodes      # Detailed node stats
./es-helper.sh monitor    # Real-time monitoring
```

---

## 🔧 **MAINTENANCE**

### **Weekly Tasks:**
```bash
./es-helper.sh health     # Check cluster health
./es-helper.sh nodes      # Review node performance
```

### **Monthly Tasks:**
```bash
./scripts/optimize-cluster.sh  # Performance optimization
./scripts/maintenance.sh       # General maintenance
```

### **Emergency Procedures:**
```bash
# Cluster issues
./scripts/fix-escoord.sh       # Fix coordinator
./es-helper.sh logs            # Check container logs

# Data recovery
./scripts/restore-from-s3-source4.sh
```

---

## 🔒 **SECURITY**

### **Authentication:**
- **URL**: `http://100.105.46.41:9200`
- **Username**: `elastic`
- **Password**: `K4a8ep8sMJMu4YxD`

### **SSL Certificates:**
- **Internal cluster**: Full SSL encryption
- **Certificate location**: `config/*/`
- **Auto-renewal**: Manual (annual)

### **S3 Credentials:**
- **Storage**: Elasticsearch keystore (secure)
- **Setup**: Via `./scripts/setup-passwords.sh`

---

## 📚 **DOCUMENTATION**

### **Complete Guides:**
- 📖 [**Scripts Documentation**](SCRIPTS-DOCUMENTATION.md) - Complete script reference
- 🚀 [**Production Ready Summary**](PRODUCTION-READY-SUMMARY.md) - Full configuration details
- 🔒 [**SSL Implementation**](SSL-IMPLEMENTATION-SUMMARY.md) - Security setup
- 📋 [**Production Deployment Plan**](PRODUCTION-DEPLOYMENT-PLAN.md) - Deployment guide

### **Quick Access:**
```bash
./es-helper.sh docs       # View documentation
./es-helper.sh help       # Show command menu
```

---

## 🎯 **CLUSTER STATUS**

### **Current Health:**
```
Status: 🟢 GREEN | Nodes: 4/4 | Shards: 100% | Memory: Optimized
```

### **Next Actions:**
- ✅ **Daily**: Run `./es-helper.sh health`
- ✅ **Weekly**: Performance review with `./es-helper.sh nodes`  
- ✅ **Monthly**: Automated backup (Oct 2, 2025 02:00)
- ✅ **As Needed**: Manual operations via `./es-helper.sh`

---

## 🚨 **EMERGENCY CONTACTS**

### **Quick Diagnostics:**
```bash
# Cluster status
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cluster/health?pretty"

# Node status
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cat/nodes?v"

# Container status
docker ps
```

### **Support Commands:**
```bash
./es-helper.sh              # Interactive menu
./scripts/daily-health-check.sh  # Full health report
docker-compose logs -f          # Live container logs
```

---

**🎉 Production-ready Elasticsearch cluster with automated backup, monitoring, and maintenance tools.**

**🔗 Access**: `http://100.105.46.41:9200` | **Helper**: `./es-helper.sh`