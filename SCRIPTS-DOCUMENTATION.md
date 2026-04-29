# 📚 ELASTICSEARCH SCRIPTS DOCUMENTATION
## Complete Guide for `/scripts` Directory

> **Server**: 100.105.46.41 | **Environment**: Production  
> **Last Updated**: September 27, 2025

---

## 🚀 **QUICK START - New Server Deployment**

When you `git pull` this project to a new server, follow this sequence:

### **Phase 1: Initial Setup (Required Order)**
```bash
# 1. Generate SSL certificates
./scripts/generate-certs.sh

# 2. Start Elasticsearch cluster  
docker-compose up -d

# 3. Setup S3 credentials in keystore
./scripts/setup-passwords.sh

# 4. Apply ILM policies and backup configuration
./scripts/apply-ilm-policy.sh
```

### **Phase 2: Verification**
```bash
# 5. Check cluster health
./scripts/daily-health-check.sh

# 6. Verify node status
./scripts/node-status.sh
```

---

## 📋 **SCRIPTS OVERVIEW BY CATEGORY**

### 🔧 **1. SETUP & INITIALIZATION**

#### **`generate-certs.sh`** ⭐ **CRITICAL - Run First**
- **Purpose**: Generate SSL certificates for all Elasticsearch nodes
- **When to use**: 
  - ✅ Fresh installation on new server
  - ✅ Certificate renewal (annual)
- **Dependencies**: None (run before docker-compose)
- **Output**: Creates certificates in `config/*/` folders
- **Usage**:
  ```bash
  ./scripts/generate-certs.sh
  # Creates: ca.crt, es-master.crt, es-data01.crt, etc.
  ```

#### **`setup-passwords.sh`** ⭐ **CRITICAL - Run After Cluster Start**
- **Purpose**: Setup S3 credentials in Elasticsearch keystore
- **When to use**:
  - ✅ After first cluster startup
  - ✅ When S3 credentials change
- **Prerequisites**: 
  - Cluster must be running (green status)
  - S3 credentials in .env file
- **Usage**:
  ```bash
  # Ensure cluster is running first
  docker-compose up -d
  sleep 30
  ./scripts/setup-passwords.sh
  ```

#### **`apply-ilm-policy.sh`** ⭐ **CRITICAL - Complete Setup**
- **Purpose**: Apply Index Lifecycle Management and backup policies
- **When to use**:
  - ✅ After S3 keystore setup
  - ✅ When updating ILM policies
- **Prerequisites**: 
  - S3 credentials in keystore
  - Cluster healthy (green)
- **What it does**:
  - Creates S3 repository: `elastic-master`
  - Applies ILM policies: `production-data-policy`, `dpt-data-policy`
  - Sets monthly backup schedule (2nd of each month)
- **Usage**:
  ```bash
  ./scripts/apply-ilm-policy.sh
  ```

---

### 📊 **2. MONITORING & HEALTH**

#### **`daily-health-check.sh`** ⭐ **RUN DAILY**
- **Purpose**: Comprehensive daily cluster health report
- **When to use**: 
  - ✅ Daily morning check
  - ✅ Before maintenance
  - ✅ After any changes
- **What it shows**:
  - Cluster status (green/yellow/red)
  - Memory usage per node
  - Disk usage (/ and /data)
  - Recent backups
  - Next scheduled backup
- **Usage**:
  ```bash
  ./scripts/daily-health-check.sh
  ```

#### **`node-status.sh`**
- **Purpose**: Detailed individual node information
- **When to use**:
  - ✅ Troubleshooting specific node issues
  - ✅ Performance investigation
- **What it shows**:
  - Per-node CPU, memory, disk
  - Node roles and assignments
  - Detailed resource breakdown
- **Usage**:
  ```bash
  ./scripts/node-status.sh
  ```

#### **`monitor.sh`**
- **Purpose**: Real-time resource monitoring
- **When to use**:
  - ✅ During high load
  - ✅ Performance troubleshooting
- **Usage**:
  ```bash
  ./scripts/monitor.sh
  ```

#### **`cluster-monitor.sh`**
- **Purpose**: Cluster-wide monitoring and metrics
- **When to use**:
  - ✅ Long-term performance analysis
- **Usage**:
  ```bash
  ./scripts/cluster-monitor.sh
  ```

---

### 💾 **3. BACKUP & RESTORE**

#### **`backup.sh`** 
- **Purpose**: Manual backup creation
- **When to use**:
  - ✅ Before major changes
  - ✅ Emergency backup
- **Usage**:
  ```bash
  ./scripts/backup.sh
  ```

#### **`restore-from-s3-source4.sh`** ⭐ **DISASTER RECOVERY**
- **Purpose**: Restore data from S3 backup (latest version)
- **When to use**:
  - ✅ Disaster recovery
  - ✅ Data migration to new server
- **Prerequisites**: S3 repository configured
- **Usage**:
  ```bash
  ./scripts/restore-from-s3-source4.sh
  ```

#### **`restore-dpt-data.sh`**
- **Purpose**: Restore specific DPT data
- **When to use**:
  - ✅ Selective DPT data recovery
- **Usage**:
  ```bash
  ./scripts/restore-dpt-data.sh
  ```

#### **Restore Scripts (Legacy)**:
- `restore-from-s3.sh` - Original restore script
- `restore-from-s3-source2.sh` - Version 2
- `restore-from-s3-source3.sh` - Version 3
- **Note**: Use `restore-from-s3-source4.sh` (latest)

---

### 🔧 **4. MAINTENANCE & OPTIMIZATION**

#### **`optimize-cluster.sh`**
- **Purpose**: Cluster performance optimization
- **When to use**:
  - ✅ Monthly maintenance
  - ✅ After adding large data
- **Usage**:
  ```bash
  ./scripts/optimize-cluster.sh
  ```

#### **`maintenance.sh`**
- **Purpose**: General maintenance tasks
- **When to use**:
  - ✅ Scheduled maintenance windows
- **Usage**:
  ```bash
  ./scripts/maintenance.sh
  ```

#### **`fix-escoord.sh`**
- **Purpose**: Fix coordinator node issues
- **When to use**:
  - ✅ When coordinator node has problems
- **Usage**:
  ```bash
  ./scripts/fix-escoord.sh
  ```

---

### 📈 **5. SCALING & NODE MANAGEMENT**

#### **`add-data-node.sh`**
- **Purpose**: Add new data node to cluster
- **When to use**:
  - ✅ Scaling up cluster
  - ✅ Adding storage capacity
- **Usage**:
  ```bash
  ./scripts/add-data-node.sh
  ```

#### **`generate-node-cert.sh`**
- **Purpose**: Generate certificates for new nodes
- **When to use**:
  - ✅ Adding new nodes
  - ✅ Certificate replacement
- **Usage**:
  ```bash
  ./scripts/generate-node-cert.sh <node-name>
  ```

---

### 🔍 **6. MONITORING & TRACKING**

#### **`monitor-restore.sh`**
- **Purpose**: Monitor restore operations progress
- **When to use**:
  - ✅ During data restore
  - ✅ Tracking restore progress
- **Usage**:
  ```bash
  ./scripts/monitor-restore.sh monitor
  ```

#### **`monitor-relocation.sh`**
- **Purpose**: Monitor shard relocation
- **When to use**:
  - ✅ During cluster rebalancing
- **Usage**:
  ```bash
  ./scripts/monitor-relocation.sh
  ```

---

### 🔒 **7. SECURITY & NETWORK**

#### **`configure-firewall.sh`**
- **Purpose**: Setup final UFW rules (idempotent) for Elasticsearch + monitoring ports
- **When to use**:
  - ✅ Initial server setup
  - ✅ Security hardening
  - ✅ Normalize rules after manual UFW changes
- **What it configures**:
  - Allows SSH `2438/tcp` from Tailscale subnet only (`100.64.0.0/10`)
  - Allows Elasticsearch API `9200/tcp` from Tailscale subnet only
  - Allows Elasticsearch transport `9300/tcp` from private Docker range (`172.16.0.0/12`)
  - Allows metrics ports `9100/9114/8080` from Tailscale subnet + localhost
  - Sets default incoming policy to deny (no explicit per-port DENY needed)
  - Removes conflicting legacy rules first (prevents `DENY` overriding `ALLOW` by order)
- **Usage**:
  ```bash
  ./scripts/configure-firewall.sh
  ```

---

## 🔄 **WORKFLOW DIAGRAMS**

### **New Server Setup Flow:**
```
1. generate-certs.sh     → SSL certificates
   ↓
2. docker-compose up -d  → Start cluster
   ↓  
3. setup-passwords.sh    → S3 keystore
   ↓
4. apply-ilm-policy.sh   → ILM + backup
   ↓
5. daily-health-check.sh → Verify setup
```

### **Daily Operations Flow:**
```
Morning:   daily-health-check.sh
Incident:  node-status.sh + monitor.sh
Backup:    backup.sh (manual if needed)
Evening:   daily-health-check.sh
```

### **Disaster Recovery Flow:**
```
1. generate-certs.sh
   ↓
2. docker-compose up -d
   ↓
3. setup-passwords.sh
   ↓
4. restore-from-s3-source4.sh
   ↓
5. apply-ilm-policy.sh
   ↓
6. daily-health-check.sh
```

---

## ⚠️ **CRITICAL DEPENDENCIES**

### **Must Run Before Cluster Start:**
- ✅ `generate-certs.sh`

### **Must Run After Cluster Start:**
- ✅ `setup-passwords.sh`
- ✅ `apply-ilm-policy.sh`

### **Can Run Anytime (Cluster Running):**
- ✅ `daily-health-check.sh`
- ✅ `node-status.sh`
- ✅ `monitor.sh`
- ✅ `backup.sh`

---

## 🎯 **RECOMMENDED SCHEDULE**

### **Daily:**
```bash
# Morning check
./scripts/daily-health-check.sh
```

### **Weekly:**
```bash
# Performance review
./scripts/node-status.sh
./scripts/monitor.sh
```

### **Monthly:**
```bash
# Maintenance
./scripts/optimize-cluster.sh
./scripts/maintenance.sh

# Manual backup before maintenance
./scripts/backup.sh
```

### **As Needed:**
```bash
# Troubleshooting
./scripts/node-status.sh
./scripts/monitor.sh
./scripts/cluster-monitor.sh

# Recovery
./scripts/restore-from-s3-source4.sh
```

---

## 🚨 **EMERGENCY PROCEDURES**

### **Cluster Down:**
```bash
1. Check logs: docker logs es-master
2. Restart: docker-compose restart
3. Monitor: ./scripts/monitor-restore.sh monitor
4. Verify: ./scripts/daily-health-check.sh
```

### **Data Loss:**
```bash
1. Stop cluster: docker-compose down
2. Start cluster: docker-compose up -d
3. Setup S3: ./scripts/setup-passwords.sh
4. Restore: ./scripts/restore-from-s3-source4.sh
5. Apply policies: ./scripts/apply-ilm-policy.sh
```

### **Node Issues:**
```bash
1. Check status: ./scripts/node-status.sh
2. Fix coordinator: ./scripts/fix-escoord.sh
3. Monitor: ./scripts/monitor.sh
```

---

## 📞 **SUPPORT COMMANDS**

```bash
# Quick cluster info
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cluster/health?pretty"

# Check indices
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cat/indices?v"

# Check snapshots
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_snapshot/elastic-master/_all"

# Check nodes
curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cat/nodes?v"
```

---

**🎯 This documentation covers all scripts in dependency order for reliable Elasticsearch cluster management.**