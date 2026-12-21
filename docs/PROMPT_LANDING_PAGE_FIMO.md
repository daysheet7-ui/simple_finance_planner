# Prompt Pembuatan Landing Page Resmi + Panel Admin CMS — fimo by daysheet

> Gunakan isi dokumen ini sebagai prompt utama pada repository/project baru landing page **`fimo by daysheet`** (misal `fimo.daysheet.id`). Dokumen ini sudah mencakup arsitektur ringan lintas akun Cloudflare (**Cloudflare Pages + Pages Functions + R2 + Supabase**), integrasi API live `wms.daysheet.id`, kustomisasi penuh (logo, nama web, warna web, warna ikon, font, WA, email, sosmed, footer/copyright), serta hardening keamanan web produksi (OWASP).

---

Buatkan website Landing Page Resmi + Panel Admin CMS dinamis untuk aplikasi Android **fimo by daysheet** (aplikasi pengatur keuangan pribadi offline-first), dengan gaya modern, bersih, super ringan, dan fokus konversi unduh APK seperti smoothcam.web.id — dilengkapi standar keamanan web produksi (OWASP hardening).

## 1. Tech Stack & Arsitektur (Ringan, Beda Akun Cloudflare Ready)

- **Frontend**: Vite + React + TypeScript + Tailwind CSS v4 (mobile-first, ringan, animasi halus tanpa library berat).
- **Code Splitting**: Route `/admin` wajib di-lazy-load (`React.lazy`) agar pengunjung landing page tidak mengunduh kode panel admin (initial bundle tetap kecil).
- **Backend / Edge**: **Cloudflare Pages + Pages Functions** (`functions/api/[[path]].ts` + `wrangler.jsonc` + binding R2 `FIMO_LANDING_R2`) agar mendukung Custom Domain lintas akun Cloudflare via **CNAME DNS Only (Proxy Mati)** dari akun DNS utama dengan SSL & CDN otomatis dari akun Cloudflare Pages.
- **Database & Auth**: Supabase PostgreSQL + Supabase Auth (login email/password khusus Admin untuk `/admin`).
- **Integrasi Live dengan API fimo yang sudah aktif** (fetch dengan timeout + cache aman + fallback bila endpoint lambat):
  - **Manifest & Link APK**: `GET https://wms.daysheet.id/api/public/fimo/version.json`
    Ambil `latest_version`, `latest_sub_version`, `release_date`, `changelog[]`, `android_abi_urls["arm64-v8a"]`, `android_abi_urls["armeabi-v7a"]`, dan `android_download_url`.
  - **Harga fimo Pro & Flash Sale**: `GET https://wms.daysheet.id/api/public/fimo/pro-config`
    Tampilkan harga asli dicoret, harga diskon, serta countdown Flash Sale otomatis bila `flash_sale_enabled` aktif.

## 2. Identitas Visual, Tema, Bahasa & Kustomisasi Dinamis dari Admin

- **Tema Default**: **Ocean Mint** (`primary: #0FA378`, `primaryDeep: #08694C`, `accent: #2DD4BF`, `iconColor: #0FA378`).
- **Toggle Pengguna di Navbar**:
  - **Bahasa**: **ID / EN** (seluruh teks landing page & konten dinamis memiliki versi ID & EN).
  - **Mode Tampilan**: **Terang / Gelap (Light / Dark Mode)** dengan penyimpanan preferensi di `localStorage`.
- **Kustomisasi Tampilan Dinamis dari Panel Admin** (diterapkan realtime lewat CSS Custom Properties `--brand-primary`, `--brand-deep`, `--brand-accent`, `--brand-icon`, `--font-sans`):
  - **Branding**: ubah **Nama Web** (default `fimo by daysheet`), tagline, upload **Logo Web** (versi terang & gelap opsional) dan **Favicon** ke R2.
  - **Warna Web & Warna Ikon**: pilih preset (**Ocean Mint**, **Neon Wave** `#7C3AED`/`#06B6D4`, atau custom color picker hex `#RRGGBB`) untuk warna utama, warna aksen, dan **warna ikon** di seluruh halaman (dilengkapi live preview di panel admin).
  - **Jenis Font**: pilih dari **whitelist Google Fonts aman** (`Plus Jakarta Sans` default, `Inter`, `Poppins`, `Outfit`, `DM Sans`, `Nunito`) yang dimuat aman & langsung mengubah tipografi seluruh website.

## 3. Keamanan Web Produksi (WAJIB DITERAPKAN)

1. **HTTP Security Headers (`public/_headers` + middleware Pages Functions)**:
   - `Strict-Transport-Security: max-age=31536000; includeSubDomains; preload`
   - `X-Content-Type-Options: nosniff`
   - `X-Frame-Options: DENY`
   - `Referrer-Policy: strict-origin-when-cross-origin`
   - `Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()`
   - `Content-Security-Policy` ketat:
     ```text
     default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src 'self' https://fonts.gstatic.com; img-src 'self' data: https:; connect-src 'self' https://wms.daysheet.id https://*.supabase.co; frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'; upgrade-insecure-requests
     ```
   - Khusus `/admin/*` & `/api/admin/*`: wajib tambahkan `Cache-Control: no-store, no-cache, must-revalidate` dan `X-Robots-Tag: noindex, nofollow`.

2. **Anti-XSS, Anti-CSS Injection & Validasi Input Ketat (`zod`)**:
   - Dilarang keras memakai `dangerouslySetInnerHTML`, `innerHTML`, atau `eval`. Semua teks CMS dirender aman sebagai React text node.
   - Validasi ketat di frontend & backend:
     - Warna hex wajib cocok regex `^#[0-9A-Fa-f]{6}$` (anti CSS injection).
     - Font wajib berasal dari enum whitelist yang diizinkan (bukan string bebas).
     - URL (sosmed, CTA, WA grup, gambar) hanya mengizinkan `https://` (atau `/media/...`); tolak keras `javascript:`, `data:`, `vbscript:`.
     - Nomor WhatsApp disanitasi hanya digit (`628...`), Email divalidasi format email RFC standar sebelum dipakai di `mailto:`.

3. **Upload Gambar Aman ke Cloudflare R2 (`/api/admin/upload`)**:
   - Hanya izinkan format raster aman: **WebP, PNG, JPG/JPEG** (**TOLAK `.svg` dan `.html`** untuk mencegah Stored XSS).
   - Verifikasi **magic bytes** file secara langsung di server (bukan hanya `Content-Type` atau ekstensi file), batasi ukuran maks **3 MB**, buat nama file acak kriptografis (`crypto.randomUUID()`), tolak path traversal (`..`, `/`), dan sajikan lewat `/media/:key` dengan `X-Content-Type-Options: nosniff`, `Content-Security-Policy: default-src 'none'`, dan `Cache-Control: public, max-age=31536000, immutable`.

4. **Anti-SQL Injection, Auth & Access Control (RBAC / RLS)**:
   - Gunakan 100% query terparameterisasi Supabase SDK + validasi `zod` di setiap endpoint `/api/admin/*`.
   - Setiap request `/api/admin/*` wajib mengirim header `Authorization: Bearer <supabase_access_token>` (anti-CSRF), diverifikasi langsung ke `GET ${SUPABASE_URL}/auth/v1/user` di server, lalu cek bahwa `user.id` terdaftar & aktif di tabel whitelist `fimo_landing_admins` (tolak `401`/`403` jika bukan admin).
   - Validasi header `Origin` pada request mutasi (`POST`/`PUT`/`DELETE`) agar hanya menerima domain resmi (`ALLOWED_ORIGIN` dari env).
   - Jangan pernah menaruh `SUPABASE_SERVICE_ROLE_KEY` di frontend (`VITE_*`); simpan hanya sebagai Cloudflare Pages Secret.
   - Jangan membocorkan stack trace atau detail error SQL mentah ke client.
   - Sertakan panduan di `README.md` tentang pencegahan **Subdomain Takeover** (wajib hapus record CNAME di akun DNS bila project Cloudflare Pages dihapus), aktivasi **DNSSEC**, dan **Cloudflare Rate Limiting** untuk `/admin` & `/api/admin/*`.

## 4. Struktur Halaman Landing Page (`/`) — Seluruh Konten Dinamis ID / EN

1. **Top Announcement / Anti-Fake-Site Bar** (bisa di-edit & on/off dari admin): pengingat bahwa ini satu-satunya situs resmi unduh **fimo by daysheet** agar terhindar dari APK palsu.
2. **Navbar Sticky**: Logo + Nama Web dinamis, menu navigasi (Fitur, Screenshot, Harga, FAQ, Hubungi Kami), toggle **ID / EN**, toggle **Terang / Gelap**, dan tombol **Unduh APK**.
3. **Hero Section**:
   - Badge versi live otomatis dari `version.json` (mis. `v1.1.0 • Sub Versi 0011 • ~12,7 MB`).
   - Headline, subheadline, CTA utama **"Unduh APK Gratis (ARM64 — Disarankan)"**, opsi **ARM32 / Universal**, dan tombol **"Lihat Fitur"**.
   - Mockup HP slider screenshot aplikasi dari R2.
4. **Trust Strip**: 100% Offline SQLite (data aman di HP), Ringan ~12 MB, Tanpa Iklan Mengganggu, Bebas Langganan Bulanan.
5. **Showcase Fitur Utama** (CRUD dari admin, ikon mengikuti `--brand-icon`, pre-seeded dengan fitur asli fimo):
   - Multi-Dompet & Desain Kartu Custom
   - Catat Pemasukan, Pengeluaran, Pindah Saldo & Multi-Input Sekaligus
   - Anggaran Kebutuhan (Needs) & Keinginan (Wants) Realtime
   - Target Tabungan (Saving Goals) & Setor/Tarik Fleksibel
   - Rekening Koran PDF & Excel Siap Cetak (langsung ke `Download/fimo by daysheet`)
   - Widget Layar Utama Android (2×2 & 4×2) + Tour Aplikasi Interaktif 29 Langkah
   - Tema Ocean Mint & Neon Wave (Terang & Gelap) + Backup/Restore SQLite
6. **Galeri Screenshot Aplikasi**: slider/grid responsif, gambar di-serve dari R2 (bisa tambah, hapus, caption, dan urutkan di admin).
7. **Perbandingan Paket Free vs fimo Pro**:
   - Harga asli coret, harga diskon, dan countdown Flash Sale live otomatis dari `/api/public/fimo/pro-config`.
   - **Free (Gratis)**: maks 4 dompet, 3 desain kartu bawaan, avatar profil, 5 kategori Needs, 5 kategori Wants, 4 target saving.
   - **fimo Pro (Sekali Bayar Seumur Hidup)**: semua tanpa batas + foto profil galeri + desain kartu custom galeri + grafik pengeluaran terboros & pendapatan terbesar.
8. **Changelog Terbaru** (otomatis dari `version.json`) & **Panduan 3 Langkah Install APK** ("Izinkan dari sumber ini").
9. **FAQ Accordion** & **Testimoni Pengguna** (CRUD dinamis dari admin).
10. **Section Hubungi Kami (Contact & Komunitas)** + **Floating Tombol WhatsApp (opsional on/off dari admin)**:
    - **Tombol Hubungi via WhatsApp**: langsung buka `https://wa.me/<nomor_wa>?text=<pesan_default>` (nomor WA & pesan default bisa diubah dari admin).
    - **Kirim Email**: tombol langsung `mailto:<email>?subject=<subjek>` + tombol salin alamat email + form tulis pesan yang otomatis membuka client email / tersimpan aman di tabel `fimo_contact_messages` dengan validasi & rate limit.
    - **Tombol Gabung Grup Komunitas WhatsApp**: default `https://chat.whatsapp.com/I13e8CczIdE1hHWrjjcVnY`.
    - **Deretan Ikon Sosial Media**: Instagram, TikTok, YouTube, X/Twitter, Telegram, Facebook/LinkedIn (hanya tampilkan yang diisi & aktif di admin).
11. **Footer Lengkap**:
    - Logo + Nama Web + deskripsi singkat, tautan cepat, kontak ringkas (WA & Email), ikon sosial media, modal Kebijakan Privasi & Syarat Ketentuan, dan baris copyright dinamis default:
      **`© 2026 fimo by daysheet.id. All rights reserved.`** (dapat diubah dari admin).

## 5. Panel Admin CMS (`/admin`)

- Login aman via Supabase Auth (`/admin/login`), otomatis verifikasi whitelist `fimo_landing_admins`.
- Tab pengelolaan:
  1. **Branding, Tema & Font**: ubah Nama Web, tagline, upload Logo & Favicon ke R2, ubah **Warna Utama / Aksen / Warna Ikon** (preset Ocean Mint, Neon Wave, atau custom hex) + pilih **Jenis Font** dari dropdown whitelist + **Live Preview** warna/font/ikon sebelum Simpan.
  2. **Hero, Pengumuman & SEO**: edit teks ID/EN, announcement bar, toggle tampil/sembunyi tiap section, SEO title/description/OG image.
  3. **Kontak, WA, Email, Sosmed & Footer**: edit **Nomor WhatsApp Hubungi Kami**, pesan default WA, toggle tombol WA melayang, **Alamat Email & subjek default**, link **Grup Komunitas WA**, link **Sosial Media**, teks **Footer & Copyright (`fimo by daysheet.id`)**, serta teks Privasi & Syarat Ketentuan.
  4. **Kelola Fitur**: CRUD kartu fitur (ID/EN, pilih ikon Lucide dari whitelist, badge, `sort_order`, aktif/nonaktif).
  5. **Galeri Screenshot (R2)**: upload drag-and-drop WebP/PNG/JPG, hapus dari R2 + DB, caption ID/EN, urutan.
  6. **FAQ & Testimoni**: CRUD + urutan + aktif/nonaktif.
  7. **Status Live Rilis & Harga Pro**: preview live data dari `wms.daysheet.id` + tombol Refresh.

## 6. Migrasi SQL Supabase (`supabase/migrations/0001_fimo_landing.sql`)

Buatkan tabel + index + trigger `updated_at` + **RLS ketat** (`SELECT` publik hanya untuk `is_active = true`; `INSERT/UPDATE/DELETE` hanya jika `EXISTS (SELECT 1 FROM public.fimo_landing_admins a WHERE a.user_id = auth.uid() AND a.is_active = true)`):

- `fimo_landing_admins` (`user_id uuid primary key`, `email text unique not null`, `is_active boolean default true`, `created_at`)
- `fimo_landing_settings` (singleton JSONB/kolom terstruktur untuk branding, `logo_url`, `favicon_url`, `theme_colors` [`primary`, `primary_deep`, `accent`, `icon_color`], `font_family`, `hero`, `announcement`, `contact` [`wa_number`, `wa_prefill_id`, `wa_prefill_en`, `show_floating_wa`, `email`, `email_subject`, `wa_group_url`], `socials[]`, `footer_copyright`, `privacy_policy`, `terms`, `seo`, `section_toggles` — ID & EN)
- `fimo_landing_features`
- `fimo_landing_screenshots`
- `fimo_landing_faqs`
- `fimo_landing_testimonials`
- `fimo_contact_messages` (opsional untuk pesan masuk dari form email, dengan RLS insert publik tervalidasi & read/delete khusus admin)

Sertakan seed data awal lengkap **fimo by daysheet** (tema default Ocean Mint, copyright `© 2026 fimo by daysheet.id`, link Grup WA komunitas) + contoh query SQL untuk mendaftarkan email admin pertama ke `fimo_landing_admins`.

## 7. Checklist Setup Domain Lintas Akun Cloudflare (di `README.md`)

1. Di **Cloudflare Akun B (Cloudflare Pages)**: deploy project → buka **Custom domains** → tambahkan `fimo.daysheet.id`.
2. Di **Cloudflare Akun A (DNS `daysheet.id`)**: tambahkan record `CNAME` `fimo` → `<nama-project>.pages.dev` dengan **Proxy Status: DNS Only (Awan Abu-abu / Proxy MATI)**, serta aktifkan **DNSSEC**.
3. Pasang Environment Variables & Secrets di Cloudflare Pages Akun B:
   - `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` (public)
   - `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `ALLOWED_ORIGIN` (secret / server-only)
   - R2 Binding: `FIMO_LANDING_R2`
4. Bila suatu hari project Pages di Akun B dihapus, segera hapus record CNAME `fimo` di Akun A untuk mencegah *Subdomain Takeover*.

## 8. Verifikasi

- Pastikan `npm run build` dan `tsc --noEmit` lulus 0 error.
- Sertakan unit/integration test untuk keamanan:
  - Validator warna hex & whitelist font (anti CSS injection).
  - Validator URL `https://` (tolak `javascript:` & `data:`).
  - Sanitasi nomor WA & validasi email.
  - Upload R2 menolak `.svg`, file >3 MB, path traversal, dan magic bytes palsu.
  - Proteksi `/api/admin/*` menolak request tanpa token / non-admin (`401`/`403`).
  - Verifikasi seluruh HTTP security headers (`CSP`, `HSTS`, `X-Frame-Options`, `X-Content-Type-Options`, `no-store` di `/admin`).
