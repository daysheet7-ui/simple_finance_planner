# Simple Financial Planner

Aplikasi pencatatan keuangan pribadi **100% offline-first** berbasis **Flutter + SQLite (`drift`)**, dioptimasi secara adaptif agar ringan, mulus, dan responsif di semua perangkat mulai dari **HP Android entry-level (RAM kecil / layar compact)** hingga **flagship, iOS, dan Tablet**.

Copyright © 2026 **daysheet.id**

---

## Fitur Utama
- **100% Offline SQLite Lokal (WAL + Indexed)**: Seluruh transaksi, saldo rekening, target saving, dan budget tersimpan aman di penyimpanan internal perangkat tanpa memerlukan internet.
- **Kartu Rekening Bertumpuk (`StackedBankCardDeck`) & Saldo Realtime**:
  - Input payment method tak terbatas lengkap dengan **12 template kartu bank/e-wallet** atau **foto kartu custom dari galeri** (otomatis di-downsample hemat RAM), serta **Saldo Awal** & **Tanggal Acuan**.
  - Animasi fisik kartu bertumpuk ke belakang (swipe ke atas/bawah) dengan indikator titik vertikal & pengaturan kartu yang tampil di Beranda.
- **Scan Struk Belanja 100% Offline (Gratis Tanpa Server/API)**:
  - Menggunakan *Google ML Kit Latin On-Device OCR* + parser struk Indonesia (Indomaret, Alfamart, minimarket, kafe, hingga bukti QRIS).
  - Mendukung simpan sebagai **1 Transaksi Gabungan** atau **Pecah per Item (Split `Needs` & `Wants`)**.
- **Alokasi Saving (Earmarking), Split Multi-Kartu, Pindah Kartu & Withdraw**:
  - Menabung tidak memotong saldo real rekening, melainkan menampilkan rincian *"Termasuk Saving Rp X"* dan *"Saldo Bebas"*.
  - Mendukung **Pindah Saldo Saving antar Payment Method** serta **Withdraw** fleksibel (sebagai pengeluaran langsung atau kembalikan ke saldo bebas).
  - Tabel **Savings Information** realtime per sumber kartu di Beranda.
- **Aktivitas Kalender, Income & Expenses (`Needs` & `Wants`)**:
  - Pencatatan interaktif berbasis **Kalender Bulanan** dan sub-pengaturan kategori dinamis (`Income`, `Needs`, `Wants`).
- **Budgeting Bulanan & Grafik `Planned vs Actual`**:
  - Plafon maksimal berdasarkan total Income bulan berjalan (semua kategori Income atau kategori pilihan) lengkap dengan indikator **Over Budget**.
  - Grafik perbandingan horizontal **Planned vs Actual** untuk `Needs`, `Wants`, dan `Savings`.
- **Laporan Rekening Koran Bulanan & Export Offline**:
  - Unduh **Rekening Koran Bulanan** formal bergaya mutasi bank/ATM hitam-putih (monospace Courier, `Saldo Sebelumnya`, `Debit`, `Kredit`, `Sisa Saldo`, dan kalimat **Terbilang** Rupiah) ke **PDF (`.pdf`)** maupun **Excel (`.xlsx`)**.
- **Performa Adaptif & Keamanan**:
  - **Mode Performa Adaptif (`Otomatis` / `Hemat` / `Tinggi`)**: mendeteksi spesifikasi perangkat secara otomatis (mematikan GPU blur offscreen berat di HP spek rendah agar bebas lag, serta mengaktifkan `RepaintBoundary` & lazy tab activation).
  - **Backup & Restore SQLite Aman**: dilengkapi pemeriksaan integritas `PRAGMA quick_check` dan *atomic rollback* otomatis.
  - **Proteksi Jaringan & Privasi Android**: `allowBackup="false"`, `usesCleartextTraffic="false"`, serta validasi ketat protokol `HTTPS` untuk cek update GitHub Releases & metadata device Supabase.

---

## Panduan Konfigurasi Mandiri

### 1. Setup Supabase (Metadata Device Anonim Saat Online — Opsional)
1. Buka **Supabase Dashboard → SQL Editor → New Query**.
2. Jalankan seluruh isi file `docs/supabase_setup.sql`.
3. Masukkan **Project URL** dan **Anon Key** melalui `--dart-define` saat build (atau di `lib/core/config/app_config.dart`).

### 2. Update Versi Tanpa Server (GitHub Releases)
File `docs/version.json` pada cabang `main` dibaca secara otomatis ketika perangkat terhubung internet:
`https://raw.githubusercontent.com/daysheet7-ui/simple_finance_planner/main/docs/version.json`

Setiap merilis versi baru:
1. Naikkan `version` di `pubspec.yaml` (misal `1.0.0+1` → `1.0.1+2`).
2. Build release APK dengan **keystore permanen yang sama** (`keystore/upload-keystore.jks`).
3. Upload APK ke **GitHub Releases** dan perbarui `docs/version.json`.

> **PENTING (Keamanan Keystore):** File `keystore/upload-keystore.jks` dan `android/key.properties` sengaja dikecualikan di `.gitignore` demi keamanan agar tidak bocor ke publik. Simpan salinan cadangan kedua file tersebut di penyimpanan pribadi Anda. Selama `applicationId` (`com.simplefinancialplanner.app`) dan keystore tetap sama, update APK akan langsung menimpa versi lama **tanpa menghilangkan data SQLite pengguna**.

---

## Perintah Preview & Build

### Live Preview Cepat (Web Device Frame)
```powershell
flutter run -d web-server --web-port=8080 --web-hostname=127.0.0.1
```
*(Atau jalankan `preview_web.bat`)*

### Build Android Release APK
```powershell
flutter build apk --release
```
Atau build APK per arsitektur CPU agar ukuran download jauh lebih ringan di semua HP:
```powershell
flutter build apk --release --split-per-abi
```
Hasil APK tersimpan di `build/app/outputs/flutter-apk/`.
