# Panduan Integrasi `wms.daysheet.id` (Iklan & Update APK Cloudflare R2)

Seluruh fitur online **fimo by daysheet** kini berjalan lewat **1 domain terpadu (`wms.daysheet.id`)** tanpa perlu subdomain tambahan dan tanpa bergantung pada GitHub public (repo GitHub aman 100% dijadikan **Private**):

- **Panel Admin Iklan:** `https://wms.daysheet.id/fimo-ads`
- **API Iklan Publik (APK):** `https://wms.daysheet.id/api/public/fimo/ads`
- **Manifest Update APK:** `https://wms.daysheet.id/api/public/fimo/version.json`
- **Gambar Banner R2:** `https://wms.daysheet.id/fimo-media/ads/<file>`
- **Download APK & Aset R2:** `https://wms.daysheet.id/fimo-media/releases/<file>`

---

## Struktur Objek di Bucket Cloudflare R2 (`fimo-releases`)

| Path / Key di Bucket `fimo-releases` | URL Publik Otomatis |
|---|---|
| `fimo/version.json` | `https://wms.daysheet.id/api/public/fimo/version.json` |
| `releases/simple-financial-planner-v1.1.0-arm64-v8a.apk` | `https://wms.daysheet.id/fimo-media/releases/simple-financial-planner-v1.1.0-arm64-v8a.apk` |
| `releases/simple-financial-planner-v1.1.0-armeabi-v7a.apk` | `https://wms.daysheet.id/fimo-media/releases/simple-financial-planner-v1.1.0-armeabi-v7a.apk` |
| `releases/simple-financial-planner.apk` | `https://wms.daysheet.id/fimo-media/releases/simple-financial-planner.apk` |
| `releases/Panduan_Penggunaan_fimo_by_daysheet.pdf` | `https://wms.daysheet.id/fimo-media/releases/Panduan_Penggunaan_fimo_by_daysheet.pdf` |
| `releases/fimo_contoh_data_lengkap.sqlite` | `https://wms.daysheet.id/fimo-media/releases/fimo_contoh_data_lengkap.sqlite` |
| `ads/<nama-banner>.jpg` | `https://wms.daysheet.id/fimo-media/ads/<nama-banner>.jpg` |

---

## Cara Upload APK & `version.json` ke Cloudflare R2

### Cara 1 — Otomatis 1 Klik (Direkomendasikan)
1. Login sekali ke Cloudflare lewat terminal:
   ```powershell
   npx wrangler login
   ```
2. Setiap kali selesai build APK (`build_release_apk.bat`), cukup double-click **`upload_release_r2.bat`**!
   Skrip otomatis mengunggah 3 APK + PDF panduan + contoh SQLite ke folder `releases/` dan mengunggah `docs/version_r2_template.json` ke `fimo/version.json`.

### Cara 2 — Upload Manual lewat Cloudflare Dashboard
1. Buka **Cloudflare Dashboard → R2 Object Storage → `fimo-releases`**.
2. Klik **Upload** → buat/masuk folder **`releases/`**, lalu upload file dari folder `release\`:
   - `simple-financial-planner-v1.1.0-arm64-v8a.apk`
   - `simple-financial-planner-v1.1.0-armeabi-v7a.apk`
   - `simple-financial-planner.apk`
3. Kembali ke root bucket → buat/masuk folder **`fimo/`**, lalu upload **`docs/version_r2_template.json`** dan pastikan nama filenya **`version.json`**.

---

## Aturan Naik Sub Versi (Tanpa Uninstall HP User)
- **Sub Versi 0001** = `pubspec.yaml` `1.1.0+5030` (`latest_build_number: 5030`, `latest_sub_version: "0001"`)
- **Sub Versi 0002** = `pubspec.yaml` `1.1.0+5031` (`latest_build_number: 5031`, `latest_sub_version: "0002"`)
- **Sub Versi 0003** = `pubspec.yaml` `1.1.0+5032` (`latest_build_number: 5032`, `latest_sub_version: "0003"`)

Setelah `https://wms.daysheet.id/api/public/fimo/version.json` mengembalikan JSON 200 OK dan tombol **Profil → Cek Pembaruan Versi** di APK berhasil mengunduh dari `wms.daysheet.id`, repository GitHub **`daysheet7-ui/simple_finance_planner`** sudah 100% aman diubah ke **Private**!
