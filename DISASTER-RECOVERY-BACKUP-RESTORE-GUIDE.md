# Disaster Recovery Elasticsearch
## Panduan Backup & Restore Snapshot Saat Server Crash

> Proyek: `/data/elastic-search`  
> Versi Elasticsearch aktif saat dokumen ini dibuat: `8.13.4`  
> Runtime: Docker (`docker.elastic.co/elasticsearch/elasticsearch:8.13.4`)  
> Target pembaca: Tim Infra/DevOps/On-call

---

## 1) Tujuan Dokumen

Dokumen ini menjelaskan langkah **step-by-step** untuk:
1. Memastikan backup snapshot tersedia dan valid.
2. Melakukan restore data saat server Elasticsearch crash.
3. Menentukan prasyarat instalasi untuk skenario **single-node** maupun **cluster**.

---

## 2) Ringkasan Arsitektur Backup di Proyek Ini

Berdasarkan konfigurasi yang aktif:
- Repository snapshot: `elastic-master`
- Storage: S3-compatible (Vultr Object Storage)
- Bucket: `es-snapshots-prod`
- Base path: `es-master-100.105.46.41-elasticsearch-snapshots`
- Policy otomatis: `monthly-backup` (SLM Elasticsearch)
- Schedule policy: `0 0 2 2 * ?` (setiap tanggal 2 jam 02:00)
- Cakupan backup policy: `indices: ["*"]` + `include_global_state: true`

> Catatan penting: Otomasi backup berjalan via **SLM internal Elasticsearch**, bukan cron Linux OS.

---

## 3) Prasyarat Wajib Sebelum Restore

### A. Kompatibilitas Versi Elasticsearch (WAJIB DICEK)

Sebelum restore snapshot, verifikasi kompatibilitas versi terlebih dahulu.

Aturan aman praktis:
1. **Paling aman:** restore ke **versi yang sama persis** dengan sumber snapshot.
2. **Umumnya didukung:** restore ke versi **lebih baru** yang kompatibel.
3. **Tidak didukung:** restore snapshot ke versi Elasticsearch **lebih lama** dari sumber.

Matriks rekomendasi operasional:

| Sumber Snapshot | Target Restore | Status | Catatan |
|---|---|---|---|
| 8.13.4 | 8.13.4 | ✅ Sangat direkomendasikan | Risiko inkompatibilitas paling rendah |
| 8.13.4 | 8.x lebih baru | ✅ Bersyarat | Lakukan uji restore di staging sebelum produksi |
| 8.13.4 | 9.x | ⚠️ Bergantung compatibility matrix resmi | Wajib validasi mapping/template/feature state |
| 8.13.4 | 8.x lebih lama / 7.x | ❌ Tidak direkomendasikan | Snapshot restore lintas downgrade umumnya tidak didukung |

Checklist kompatibilitas versi:
- Cek `version.number` cluster target.
- Cek versi snapshot dari metadata snapshot.
- Jika beda minor/major, lakukan test restore di non-prod.
- Verifikasi index template, ILM/SLM policy, dan security realm setelah restore.

> Rekomendasi untuk lingkungan ini: gunakan target `8.13.4` saat recovery utama, lalu upgrade setelah layanan stabil.

### B. Prasyarat Umum (Single/Cluster)

1. Versi Elasticsearch target harus kompatibel dengan snapshot sumber.
2. Akses network ke endpoint Elasticsearch dan S3 harus terbuka.
3. Kredensial S3 harus dimasukkan ke Elasticsearch keystore.
4. Repository snapshot harus terdaftar dan lolos verifikasi (`_verify`).
5. Ruang disk cukup untuk hasil restore + overhead segment merge.
6. Jangan restore ke cluster produksi aktif tanpa rencana downtime/isolasi.
7. Pastikan `cluster.routing.allocation.disk.watermark` tidak menghambat alokasi shard.
8. Pastikan waktu server sinkron (NTP) untuk log/audit recovery.

### C. Prasyarat Single-Node

Gunakan ini untuk recovery cepat darurat (RTO cepat, skala kecil):

- Konfigurasi node:
  - `discovery.type=single-node`
  - Role minimal: `master,data,ingest` (all-in-one)
- Resource minimal yang disarankan:
  - CPU: 4 vCPU
  - RAM: 8-16 GB
  - JVM heap: 50% RAM (maks 31 GB)
- Risiko:
  - Tidak high availability (jika node mati, layanan berhenti).
  - Throughput indexing/search lebih rendah dibanding cluster.
   - Waktu pemulihan bisa lebih lama saat data > ratusan GB.

### D. Prasyarat Cluster (Rekomendasi Produksi)

Untuk lingkungan produksi berkelanjutan:

- Minimal direkomendasikan:
  - 3 node master-eligible (quorum stabil)
  - 2+ data node
  - 1 coordinating node (opsional tapi direkomendasikan)
- Resource disesuaikan dengan volume data dan shard.
- Keuntungan:
  - HA lebih baik
  - Rolling maintenance lebih aman
  - Restore dan rebalance lebih stabil
   - Kinerja query/indexing lebih konsisten setelah recovery

> Kondisi proyek saat ini: deployment menggunakan topologi multi-node (`es-master`, `es-data01`, `es-data02`, `es-coord`).

---

## 4) SOP Verifikasi Backup (Sebelum Disaster)

Lakukan pengecekan ini secara berkala:

1. Cek status SLM:
   - Endpoint: `/_slm/status`
   - Pastikan `operation_mode = RUNNING`

2. Cek policy backup:
   - Endpoint: `/_slm/policy/monthly-backup`
   - Pastikan `indices=["*"]` dan `include_global_state=true`

3. Cek snapshot terbaru:
   - Endpoint: `/_snapshot/elastic-master/_all`
   - Pastikan snapshot terakhir status `SUCCESS`

4. Cek detail snapshot:
   - Endpoint: `/_snapshot/elastic-master/<snapshot_name>`
   - Pastikan `failures=0`

5. Cek status shard snapshot:
   - Endpoint: `/_snapshot/elastic-master/<snapshot_name>/_status`
   - Pastikan `failed=0` dan shard `done = total`

6. Cek kelengkapan data snapshot:
   - Pastikan `indices_count` masuk akal terhadap jumlah index produksi saat backup dibuat.
   - Pastikan tidak ada index bisnis kritikal yang missing.

7. Cek metadata policy:
   - Pastikan retention policy masih sesuai (`max_count`, `expire_after`).
   - Pastikan `next_execution_millis` valid (tidak null/0).

---

## 5) SOP Restore Full Data Saat Server Crash (Step-by-Step)

Skenario: server/cluster crash dan ingin mengembalikan seluruh data dari snapshot.

### Step 1 — Stabilkan insiden

- Isolasi node yang rusak.
- Tentukan target recovery:
  - Recovery cepat (single-node sementara), atau
  - Recovery produksi penuh (cluster).

### Step 2 — Siapkan host dan runtime

1. Install Docker + Docker Compose plugin.
2. Pull source repo ini ke server target.
3. Pastikan file `.env` valid (password + JVM options).
4. Pastikan image yang dipakai kompatibel (disarankan `8.13.4` untuk fase restore).

### Step 3 — Start Elasticsearch baseline

1. Jalankan cluster baseline dari `docker-compose.yml`.
2. Tunggu sampai cluster status minimal `yellow`.
3. Verifikasi seluruh node inti sudah join (khusus mode cluster).

### Step 4 — Setup S3 credentials ke keystore

Jalankan script:
- `./scripts/setup-passwords.sh`

Tujuan:
- Mengisi `s3.client.default.access_key` dan `s3.client.default.secret_key` di setiap node.

### Step 5 — Register & verify repository snapshot

Pilihan cepat (sesuai repo ini):
- Jalankan `./scripts/apply-ilm-policy.sh`

Script ini akan:
- Mendaftarkan repository `elastic-master`
- Melakukan verifikasi repository
- Menerapkan ILM + SLM policy

Validasi tambahan setelah step ini:
- Repository harus `acknowledged=true`
- `_verify` harus menampilkan node verifier
- Tidak ada error kredensial S3

### Step 6 — Pilih snapshot untuk restore

1. List snapshot:
   - `/_snapshot/elastic-master/_all`
2. Pilih snapshot terakhir status `SUCCESS`.

### Step 7 — Eksekusi restore full cluster data

**Opsi A (Full Restore + Global State)**
- Gunakan saat ingin mengembalikan cluster mendekati kondisi asal.
- Parameter penting:
  - `indices: "*"`
  - `include_global_state: true`
   - Cocok untuk environment baru/clean

**Opsi B (Data-only Restore)**
- Gunakan jika tidak ingin menimpa state/setting global cluster saat ini.
- Parameter penting:
  - `indices: "*"`
  - `include_global_state: false`
   - Cocok untuk cluster existing dengan konfigurasi aktif

Contoh payload restore (full + global state):

```json
{
   "indices": "*",
   "ignore_unavailable": true,
   "include_global_state": true,
   "include_aliases": true
}
```

Contoh payload restore (data-only):

```json
{
   "indices": "*",
   "ignore_unavailable": true,
   "include_global_state": false,
   "include_aliases": true
}
```

> Rekomendasi aman: di lingkungan baru/clean, gunakan Opsi A.  
> Di lingkungan existing yang sudah punya setting khusus, evaluasi dulu sebelum memakai global state.

### Step 8 — Monitor progress restore

Pantau endpoint:
- `/_recovery?active_only=true`
- `/_cat/indices?v`
- `/_cluster/health`

Target kondisi akhir:
- Tidak ada recovery aktif
- Indices utama kembali muncul
- Health minimal `yellow`, target akhir `green`

Indikator kualitas restore:
- `failed_shards = 0`
- Tidak ada unassigned shard kritikal
- Query sampling untuk index prioritas berhasil

### Step 9 — Validasi pasca-restore

Checklist validasi:
1. Jumlah index sesuai ekspektasi.
2. Query sampling data berhasil.
3. Aplikasi upstream/downstream terkoneksi normal.
4. Snapshot policy tetap aktif (`_slm/status=RUNNING`).
5. Backup berikutnya punya jadwal `next_execution_millis` valid.
6. Verifikasi role/user/security jika menggunakan security features.
7. Verifikasi ILM rollover masih berjalan untuk index yang aktif tulis.

### Step 10 — Hardening setelah pulih

1. Aktifkan monitoring harian (`./scripts/daily-health-check.sh`).
2. Lakukan test restore berkala di environment non-prod.
3. Simpan laporan insiden + RTO/RPO aktual.

---

## 6) SOP Restore Selektif (Per Index)

Jika hanya sebagian index yang ingin dipulihkan:

1. Gunakan script interaktif:
   - `./scripts/restore-from-s3-source4.sh`
2. Pilih snapshot.
3. Pilih index yang tersedia.
4. Pilih mode rename index (prefix/non-prefix) untuk menghindari konflik.

Cocok untuk:
- Recovery data parsial
- Validasi data sebelum full cutover
- Forensik data historis tanpa mengganggu index aktif

Tips aman restore selektif:
- Gunakan prefix rename untuk hindari tabrakan index.
- Bandingkan doc count sebelum swap/cutover.
- Lakukan reindex jika ingin merger ke index produksi aktif.

---

## 7) Kapan Pakai Single-Node vs Cluster?

- Pilih **single-node** jika:
  - Prioritas utama adalah layanan cepat naik sementara.
  - Infrastruktur terbatas sementara waktu.

- Pilih **cluster** jika:
  - Sistem sudah kembali ke mode produksi.
  - Butuh HA, stabilitas, dan performa jangka panjang.

Strategi praktis:
1. Recovery cepat di single-node (sementara).
2. Migrasi bertahap ke cluster produksi.
3. Verifikasi konsistensi data.

---

## 8) Troubleshooting Umum

1. **Repository verify gagal**
   - Cek keystore S3 sudah terisi.
   - Cek endpoint/bucket dan firewall egress.

2. **Snapshot tidak ditemukan**
   - Cek nama repository dan `base_path`.
   - Cek bucket/object prefix.

3. **Restore conflict index already exists**
   - Gunakan rename pattern saat restore, atau
   - Hapus index lama (hati-hati, destructive).

4. **Cluster tetap yellow lama**
   - Cek allocation explain API.
   - Cek kapasitas disk/RAM dan jumlah replica.

5. **Restore lambat**
   - Cek limit throughput snapshot (`max_snapshot_bytes_per_sec`).
   - Cek bandwidth network ke object storage.

6. **Error incompatibility version**
   - Samakan versi target dengan versi snapshot (minimal pada fase restore).
   - Lakukan upgrade bertahap setelah data berhasil pulih.

7. **Unassigned shard setelah restore**
   - Cek disk watermark, replica count, dan alokasi tier.
   - Turunkan replica sementara jika cluster belum lengkap.

---

## 9) Checklist Operasional (Ringkas)

### Harian
- Cek health (`green/yellow/red`)
- Cek snapshot terakhir sukses

### Bulanan
- Verifikasi policy SLM dan retention
- Simulasi restore parsial

### Triwulan
- Simulasi full disaster recovery
- Review kapasitas dan shard strategy

---

## 10) Referensi File di Repository

- `scripts/setup-passwords.sh` → setup kredensial S3 ke keystore
- `scripts/apply-ilm-policy.sh` → register repository + apply policy
- `scripts/backup.sh` → manual backup
- `scripts/restore-from-s3-source4.sh` → restore selektif interaktif
- `scripts/daily-health-check.sh` → validasi kesehatan + backup schedule

---

## 11) Runbook Cepat (30 Menit Pertama Insiden)

Tujuan bagian ini adalah panduan ringkas ketika kondisi darurat.

1. **Menit 0-5**
   - Konfirmasi insiden dan scope dampak.
   - Freeze perubahan non-esensial.

2. **Menit 5-10**
   - Naikkan baseline Elasticsearch dengan versi kompatibel (`8.13.4`).
   - Pastikan endpoint API responsif.

3. **Menit 10-15**
   - Setup S3 keystore (`setup-passwords.sh`).
   - Verifikasi repository snapshot.

4. **Menit 15-20**
   - Pilih snapshot `SUCCESS` terbaru.
   - Jalankan restore (full/global state atau data-only sesuai keputusan).

5. **Menit 20-30**
   - Monitor recovery aktif.
   - Validasi index prioritas bisnis.
   - Komunikasikan ETA pemulihan ke stakeholder.

---

## Lampiran: Template Endpoint API Penting

- `GET /_slm/status`
- `GET /_slm/policy/monthly-backup`
- `GET /_snapshot/elastic-master/_all`
- `GET /_snapshot/elastic-master/<snapshot_name>`
- `GET /_snapshot/elastic-master/<snapshot_name>/_status`
- `POST /_snapshot/elastic-master/<snapshot_name>/_restore`
- `GET /_recovery?active_only=true`
- `GET /_cluster/health`

---

Dokumen ini disusun agar bisa dijalankan operator secara berurutan saat kejadian crash, dengan keputusan yang jelas antara mode single-node dan cluster.