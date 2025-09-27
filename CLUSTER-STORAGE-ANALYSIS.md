# Elasticsearch Cluster Storage Analysis

## 📊 Overview

Analisis komprehensif penggunaan storage pada Elasticsearch production cluster dengan 38 indices dan total 3.37 miliar dokumen.

**Tanggal Analisis**: 27 September 2025  
**Cluster**: elastic-production  
**Nodes**: 4 (es-master, es-coord, es-data01, es-data02)

---

## 🔢 Current Cluster Statistics

### Total Indices
- **Jumlah**: 38 indices
- **Total Documents**: 3,370,475,603 (3.37 miliar)
- **Deleted Documents**: 672,854,179
- **Current Storage**: 1.1TB (1,223GB)

### Node Distribution
| Node | Disk Used | Disk Available | Total Capacity | Usage % | Shards |
|------|-----------|----------------|----------------|---------|--------|
| es-coord | 756.6GB | 122.4GB | 879.1GB | 86% | 1 |
| es-data01 | 756.6GB | 122.4GB | 879.1GB | 86% | 22 |
| es-data02 | 478.7GB | 359.3GB | 838.1GB | 57% | 34 |

**Total Cluster Capacity**: 2.6TB (2,596GB)

---

## 🏆 Top 10 Largest Indices

| Rank | Index | Documents | Total Size | Primary Size | Replica |
|------|-------|-----------|------------|--------------|---------|
| 1 | dpt_data | 1,475,027,104 | 383.8GB | 383.8GB | ❌ No |
| 2 | bpjs | 272,788,202 | 250.1GB | 125GB | ✅ Yes |
| 3 | data_leak | 91,199,998 | 240GB | 120GB | ✅ Yes |
| 4 | register | 1,304,401,299 | 118.3GB | 118.3GB | ❌ No |
| 5 | indonesia | 67,097,328 | 65.7GB | 32.8GB | ✅ Yes |
| 6 | tnkb3 | 35,957,183 | 23.5GB | 11.7GB | ✅ Yes |
| 7 | bukalapak | 12,957,566 | 13.4GB | 6.7GB | ✅ Yes |
| 8 | indihome | 13,812,652 | 10.3GB | 10.3GB | ❌ No |
| 9 | malindoair | 45,992,940 | 10.2GB | 10.2GB | ❌ No |
| 10 | dpt_data_vmax | 31,479,115 | 7.8GB | 7.8GB | ❌ No |

---

## 🔄 Replica Analysis

### Indices WITH Replicas (12 indices)
- bpjs, data_leak, indonesia, tnkb3, bukalapak
- mypertamina_users, travelio, kreditplus, vaccines_data
- pln, cop, monitoring indices, etc.

### Indices WITHOUT Replicas (26 indices)
- **Major**: dpt_data (383.8GB), register (118.3GB)
- **Medium**: indihome (10.3GB), malindoair (10.2GB), dpt_data_vmax (7.8GB)
- **Small**: Various indices < 3GB

---

## 📈 Storage Projection with Full Replication

### Scenario: All Indices with 1 Replica

#### Additional Storage Required
```
dpt_data:           +383.8GB
register:           +118.3GB  
indihome:           +10.3GB
malindoair:         +10.2GB
dpt_data_vmax:      +7.8GB
Other indices:      ~15GB
------------------------
Total Additional:   ~545GB
```

#### Projected Total Storage
```
Current Storage:    1,223GB (1.2TB)
Additional needed:  +545GB
------------------------
Total with replicas: 1,668GB (1.6TB)
```

### Capacity Analysis
| Metric | Current | With All Replicas |
|--------|---------|-------------------|
| **Storage Usage** | 1.2TB (47%) | 1.6TB (63%) |
| **Available Space** | 1.4TB | 1.0TB |
| **Safety Margin** | 53% | 37% |

---

## ⚠️ Risk Assessment

### Current Risks
- **High disk usage** on es-coord (86%) and es-data01 (86%)
- **No redundancy** for critical indices (dpt_data, register)
- **Single point of failure** for 26 indices

### With Full Replication
- **Increased safety** with full redundancy
- **Higher disk usage** (63% cluster-wide)
- **Reduced available space** (37% remaining)

---

## 🎯 Recommendations

### Priority 1: Critical Indices
Enable replicas for business-critical indices:
```bash
# dpt_data (largest index)
curl -u elastic:password -X PUT "http://cluster:9200/dpt_data/_settings" \
  -H 'Content-Type: application/json' -d'{"index":{"number_of_replicas":1}}'

# register (high document count)
curl -u elastic:password -X PUT "http://cluster:9200/register/_settings" \
  -H 'Content-Type: application/json' -d'{"index":{"number_of_replicas":1}}'
```

### Priority 2: Medium Indices
Consider replicas for medium-sized indices:
- indihome (10.3GB)
- malindoair (10.2GB)
- dpt_data_vmax (7.8GB)

### Priority 3: Monitoring
- Set up disk usage alerts at 80% threshold
- Implement automated cleanup for old monitoring indices
- Consider ILM policies for log rotation

---

## 📋 Implementation Plan

### Phase 1: Immediate (1-2 days)
1. ✅ Enable replica for mypertamina_users (completed)
2. Monitor disk usage on es-coord and es-data01
3. Set up disk usage alerts

### Phase 2: Critical Replicas (1 week)
1. Enable replica for dpt_data (+384GB)
2. Enable replica for register (+118GB)
3. Monitor cluster stability

### Phase 3: Complete Replication (2-4 weeks)
1. Enable replicas for remaining medium indices
2. Optimize shard allocation across nodes
3. Implement disk cleanup automation

---

## 🔍 Monitoring Commands

### Check Cluster Health
```bash
curl -u elastic:password -X GET "http://cluster:9200/_cluster/health?pretty"
```

### Monitor Disk Usage
```bash
curl -u elastic:password -X GET "http://cluster:9200/_cat/allocation?v"
```

### Check Index Sizes
```bash
curl -u elastic:password -X GET "http://cluster:9200/_cat/indices?v&s=store.size:desc"
```

### Monitor Shard Allocation
```bash
curl -u elastic:password -X GET "http://cluster:9200/_cat/shards?v"
```

---

## 📝 Notes

- **Watermark Settings**: Currently at default (80%/90%/95%)
- **Network**: All nodes connected via docker network "elasticsearch"
- **Security**: SSL enabled with certificate-based authentication
- **Backup**: S3 repositories configured (SOURCE2, SOURCE3, SOURCE4)
- **Monitoring**: Prometheus + Grafana stack deployed

---

## 🚀 Conclusion

Cluster masih mampu menampung semua replica dengan kapasitas tersisa 1TB (37%). Implementasi bertahap direkomendasikan dengan prioritas pada indices kritikal untuk meningkatkan availability dan disaster recovery capability.

**Status**: ✅ Cluster healthy, ready for selective replication implementation

---

*Last Updated: 27 September 2025*  
*Next Review: 1 October 2025*