# Panduan Integrasi `wms.daysheet.id` (Iklan & Promo) & Cloudflare R2 (Update APK Private Repo)

Dokumen ini berisi spesifikasi tepat yang sudah dihubungkan di dalam APK **fimo by daysheet (`v1.1.0 • Sub Versi 0001` / Build 5030 ke atas)** agar:
1. Repository GitHub dapat langsung dijadikan **Private** tanpa memutus fitur update otomatis di dalam aplikasi.
2. File APK & `version.json` didistribusikan dari **Cloudflare R2** (gratis egress/bandwidth).
3. Iklan notifikasi & banner di halaman Profil dikelola penuh dari panel **`wms.daysheet.id`** dan **hanya muncul saat user sedang online**.

---

## 1. Setup Cloudflare R2 untuk Distribusi APK & Auto-Update

### A. Buat Bucket & Custom Domain di Cloudflare Dashboard
1. Buka **Cloudflare Dashboard → R2 Object Storage → Create bucket**, beri nama misalnya **`fimo-releases`**.
2. Masuk ke tab **Settings → Custom Domains → Connect Domain** lalu masukkan subdomain:
   - **`dl.daysheet.id`** *(Cloudflare akan otomatis membuat DNS & SSL HTTPS)*.
3. *(Opsional)* Jika ingin memakai URL R2 lain (mis. `https://cdn.daysheet.id` atau `https://pub-xxxx.r2.dev`), cukup tulis di `env.local.json`:
   ```json
   {
     "UPDATE_MANIFEST_URL": "https://dl.daysheet.id/fimo/version.json",
     "UPDATE_MANIFEST_FALLBACK_URL": "https://wms.daysheet.id/api/public/fimo/version.json",
     "ADS_FEED_URL": "https://wms.daysheet.id/api/public/fimo/ads"
   }
   ```

### B. Struktur File di Dalam Bucket R2 (`fimo-releases`)
Unggah file-file berikut ke dalam folder `fimo/` di bucket R2:
- `fimo/version.json` *(atur Cache-Control `no-cache, max-age=60` agar update cepat terdeteksi)*
- `fimo/simple-financial-planner-v1.1.0-arm64-v8a.apk` *(HP modern ~30 MB)*
- `fimo/simple-financial-planner-v1.1.0-armeabi-v7a.apk` *(HP lama 32-bit ~29 MB)*
- `fimo/simple-financial-planner.apk` *(Universal ~78 MB)*
- `fimo/ads/<nama-gambar>.webp` atau `.jpg` *(gambar banner iklan dari panel WMS)*

### C. Format `fimo/version.json` di Cloudflare R2
Salin template dari `docs/version_r2_template.json`:
```json
{
  "latest_version": "1.1.0",
  "latest_build_number": 5030,
  "latest_sub_version": "0001",
  "release_date": "2026-12-18",
  "force_update": false,
  "changelog": [
    "Notifikasi aksi jelas saat simpan, ubah, dan hapus data",
    "Cadangkan data & Ekspor Rekening Koran langsung tersimpan di folder Download/fimo by daysheet",
    "Notifikasi info & promo terbaru langsung dari server saat online"
  ],
  "android_download_url": "https://dl.daysheet.id/fimo/simple-financial-planner.apk",
  "android_abi_urls": {
    "arm64-v8a": "https://dl.daysheet.id/fimo/simple-financial-planner-v1.1.0-arm64-v8a.apk",
    "armeabi-v7a": "https://dl.daysheet.id/fimo/simple-financial-planner-v1.1.0-armeabi-v7a.apk"
  },
  "ios_download_url": "https://daysheet.id"
}
```
> **Aturan Naik Sub Versi (tanpa uninstall HP lama):**
> - **Sub Versi 0001** = `pubspec.yaml` `1.1.0+5030` (`latest_build_number: 5030`, `latest_sub_version: "0001"`)
> - **Sub Versi 0002** = `pubspec.yaml` `1.1.0+5031` (`latest_build_number: 5031`, `latest_sub_version: "0002"`)
> - **Sub Versi 0003** = `pubspec.yaml` `1.1.0+5032` (`latest_build_number: 5032`, `latest_sub_version: "0003"`)
>
> Anda bisa langsung menjalankan skrip **`upload_release_r2.bat`** untuk mengunggah 3 APK + `version.json` ke Cloudflare R2 sekaligus. Setelah `https://dl.daysheet.id/fimo/version.json` aktif, repo GitHub aman 100% diubah menjadi **Private**!

---

## 2. Setup Panel Iklan & Promo di `wms.daysheet.id`

### A. Endpoint Publik yang Dipanggil APK (Hanya Saat Online)
Buat 1 endpoint publik `GET` (tanpa login, return `Content-Type: application/json`):
```
GET https://wms.daysheet.id/api/public/fimo/ads
```
*(Opsional: buat juga `GET https://wms.daysheet.id/api/public/fimo/version.json` sebagai cadangan otomatis bila `dl.daysheet.id` sedang maintenance.)*

### B. Format Respons JSON (`GET https://wms.daysheet.id/api/public/fimo/ads`)
```json
{
  "ads": [
    {
      "id": "ad-20261218-02",
      "title": "Paket Eksklusif Template Keuangan Pro",
      "description": "Promo khusus pengguna fimo by daysheet! Dapatkan diskon spesial akhir tahun hanya 3 hari.",
      "banner_image_url": "https://dl.daysheet.id/fimo/ads/banner-promo-des.jpg",
      "action_url": "https://daysheet.id/promo",
      "action_label": "Cek di sini",
      "badge": "Promo",
      "published_at": "2026-12-18T09:00:00+07:00",
      "expires_at": "2026-12-31T23:59:59+07:00",
      "priority": 10,
      "is_active": true,
      "show_in_banner": true,
      "show_in_notification": true
    },
    {
      "id": "ad-20261215-01",
      "title": "Tips Mengatur Dana Darurat 2027",
      "description": "Pelajari cara membagi saldo tabungan agar target impian tercapai lebih cepat.",
      "banner_image_url": "https://dl.daysheet.id/fimo/ads/banner-tips.jpg",
      "action_url": "https://daysheet.id/artikel/dana-darurat",
      "action_label": "Baca Selengkapnya",
      "badge": "Info",
      "published_at": "2026-12-15T10:00:00+07:00",
      "expires_at": null,
      "priority": 5,
      "is_active": true,
      "show_in_banner": true,
      "show_in_notification": true
    }
  ]
}
```

### C. Penjelasan Field & Perilaku di APK
| Field | Wajib? | Fungsi di APK |
|---|---|---|
| `id` | Ya | ID unik iklan; dipakai APK untuk mendeteksi notifikasi baru (titik merah di lonceng Beranda). |
| `title` | Ya | Judul iklan di halaman Notifikasi & fallback banner. |
| `description` | Opsional | Penjelasan lengkap iklan di halaman Notifikasi & popup detail banner. |
| `banner_image_url` | Opsional | URL HTTPS gambar banner (disarankan ukuran **`1080 × 420 px`**, rasio ~`2.5:1`, JPG/WebP < 150 KB di-host di R2). |
| `action_url` | Opsional | Link HTTPS tujuan saat banner atau tombol CTA diklik (otomatis dibuka di browser). |
| `action_label` | Opsional | Teks tombol CTA (default: `"Cek di sini"`). |
| `badge` | Opsional | Label kecil (mis. `"Promo"`, `"Baru"`, `"Info"`). |
| `published_at` | Ya | Tanggal publish format ISO-8601. **APK otomatis mengurutkan dari tanggal TERBARU/TERBESAR ke TERLAMA** (atas→bawah di Notifikasi, kiri→kanan di Banner Profil) dan menampilkan tanggalnya. |
| `expires_at` | Opsional | Bila lewat dari waktu sekarang, APK otomatis menyembunyikan iklan tersebut. |
| `is_active` | Ya | Set `false` dari panel WMS untuk langsung menurunkan iklan tanpa update APK. |
| `show_in_banner` | Opsional | `true` = tampil di carousel banner halaman Profil (default `true`). |
| `show_in_notification` | Opsional | `true` = tampil di daftar lonceng Notifikasi Beranda (default `true`). |

### D. Contoh Skema Tabel Database untuk Admin Panel `wms.daysheet.id`
```sql
CREATE TABLE fimo_ads (
  id VARCHAR(64) PRIMARY KEY,
  title VARCHAR(140) NOT NULL,
  description TEXT DEFAULT '',
  banner_image_url TEXT NULL,
  action_url TEXT NULL,
  action_label VARCHAR(40) DEFAULT 'Cek di sini',
  badge VARCHAR(24) DEFAULT 'Promo',
  published_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMP WITH TIME ZONE NULL,
  priority INT NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  show_in_banner BOOLEAN NOT NULL DEFAULT TRUE,
  show_in_notification BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);
```
- **Query API Publik di `wms.daysheet.id`**:
  ```sql
  SELECT id, title, description, banner_image_url, action_url, action_label,
         badge, published_at, expires_at, priority, is_active,
         show_in_banner, show_in_notification
  FROM fimo_ads
  WHERE is_active = TRUE
    AND published_at <= NOW()
    AND (expires_at IS NULL OR expires_at > NOW())
  ORDER BY published_at DESC, priority DESC, id DESC
  LIMIT 30;
  ```
- **Header HTTP yang disarankan** di `wms.daysheet.id`:
  - `Content-Type: application/json; charset=utf-8`
  - `Cache-Control: public, max-age=60` *(agar hemat server tapi perubahan iklan langsung aktif dalam 1 menit)*
  - `Access-Control-Allow-Origin: *` *(bila juga dites di Web Preview)*
