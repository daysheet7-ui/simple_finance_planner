# Panduan Integrasi **fimo Pro** (`wms.daysheet.id` + Lynk.id API)

Dokumen ini berisi panduan lengkap dan **prompt siap tempel** untuk membangun sistem pengaturan harga **fimo Pro**, pembayaran **Lynk.id (Pay What You Want / Fixed Price)**, dan verifikasi lisensi otomatis di sisi server **`wms.daysheet.id`**.

> **KEAMANAN WAJIB ⚠️**
>
> - **JANGAN pernah menyimpan `LYNK_API_KEY` atau `LYNK_MERCHANT_KEY` di dalam kode Flutter/APK atau repository GitHub.**
> - Simpan seluruh secret Lynk.id **HANYA di Cloudflare Worker Secrets** pada proyek `wms.daysheet.id`:
>   ```bash
>   npx wrangler secret put LYNK_API_KEY
>   npx wrangler secret put LYNK_MERCHANT_KEY
>   npx wrangler secret put LYNK_POOL_BLOCK_ID
>   ```
> - Jika `LYNK_API_KEY` pernah dibagikan di chat/screenshot, segera **Regenerate / Rotate API Key** di dashboard Lynk.id lalu masukkan key terbaru ke Cloudflare Worker Secret.

---

## 1. SQL Supabase (Jalankan di Supabase SQL Editor `wms.daysheet.id`)

```sql
-- 1. Konfigurasi Harga & Mode Pembayaran fimo Pro (1 baris aktif, diatur dari panel WMS)
create table if not exists public.fimo_pro_config (
  id integer primary key default 1 check (id = 1),
  enabled boolean not null default true,
  currency text not null default 'IDR',
  price_idr integer not null default 49000,
  original_price_idr integer null,
  is_pay_what_you_want boolean not null default true,
  min_price_idr integer not null default 1,
  suggested_price_idr integer not null default 49000,
  promo_badge text null default 'Bayar Seikhlasnya',
  promo_note text null default 'Bayar sekali seumur hidup (Pay What You Want) melalui Lynk.id.',
  checkout_url text not null default 'https://daysheet.id',
  support_url text not null default 'https://daysheet.id',
  updated_at timestamptz not null default now()
);

insert into public.fimo_pro_config (id) values (1)
on conflict (id) do nothing;

-- 2. Log Inisiasi Checkout dari APK (menghubungkan install_id + email sebelum bayar)
create table if not exists public.fimo_pro_orders (
  id uuid primary key default gen_random_uuid(),
  order_ref text unique not null,
  install_id text not null,
  email text null,
  display_name text null,
  expected_amount_idr integer null,
  status text not null default 'pending', -- pending | paid | expired
  created_at timestamptz not null default now(),
  paid_at timestamptz null
);

create index if not exists idx_fimo_pro_orders_email on public.fimo_pro_orders (lower(email));
create index if not exists idx_fimo_pro_orders_install on public.fimo_pro_orders (install_id);

-- 3. Daftar Lisensi Pro Aktif (terbit otomatis dari webhook Lynk.id atau dibuat manual dari admin WMS)
create table if not exists public.fimo_pro_licenses (
  id uuid primary key default gen_random_uuid(),
  license_code text unique not null,
  email text null,
  paid_amount integer not null default 0,
  currency text not null default 'IDR',
  source text not null default 'lynk_webhook', -- lynk_webhook | admin_manual
  lynk_ref_id text unique null,
  lynk_block_id text null,
  bound_install_ids text[] not null default '{}',
  max_devices integer not null default 3,
  status text not null default 'active', -- active | revoked
  notes text null,
  activated_at timestamptz not null default now(),
  last_verified_at timestamptz null,
  created_at timestamptz not null default now()
);

create index if not exists idx_fimo_pro_licenses_email on public.fimo_pro_licenses (lower(email));
create index if not exists idx_fimo_pro_licenses_code on public.fimo_pro_licenses (upper(license_code));

-- Aktifkan RLS (akses hanya lewat Service Role / Backend Cloudflare Worker WMS)
alter table public.fimo_pro_config enable row level security;
alter table public.fimo_pro_orders enable row level security;
alter table public.fimo_pro_licenses enable row level security;
```

---

## 2. Kontrak Endpoint yang Sudah Terpasang di APK Flutter

APK **fimo by daysheet** sudah otomatis memanggil 3 endpoint berikut di `wms.daysheet.id`:

| Endpoint                        | Method | Fungsi                                                                                                                                                                                                                                                 |
| ------------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `/api/public/fimo/pro-config`   | `GET`  | Mengambil harga Pro, status `is_pay_what_you_want`, `min_price_idr`, `suggested_price_idr`, `promo_badge`, `promo_note`, dan `checkout_url`.                                                                                                           |
| `/api/public/fimo/pro-checkout` | `POST` | Mencatat `install_id`, `email`, `amount_idr`, `display_name` di `fimo_pro_orders` dan mengembalikan `{ ok: true, checkout_url, order_ref }`.                                                                                                           |
| `/api/public/fimo/verify-pro`   | `POST` | Memeriksa `{ install_id, email?, license_code? }` pada `fimo_pro_licenses`. Jika aktif & dalam batas perangkat (`max_devices`), bind `install_id` lalu balas `{ active: true, plan: "pro", license_code, email, paid_amount, activated_at, message }`. |
| `/api/webhooks/lynk`            | `POST` | Menerima webhook pembayaran sukses dari Lynk.id, memverifikasi signature dengan `LYNK_MERCHANT_KEY`, mengecek `amount >= min_price_idr`, lalu otomatis menerbitkan `license_code` (`FIMO-XXXX-XXXX`) di `fimo_pro_licenses`.                           |

---

## 3. Prompt Siap Tempel untuk Proyek `wms.daysheet.id` (`System_Daysheet`)

Salin dan tempel prompt berikut ke AI / editor proyek **`wms.daysheet.id`**:

```text
Tambahkan modul manajemen paket "fimo Pro" (pengaturan harga dinamis + pembayaran Lynk.id Pay What You Want + verifikasi lisensi otomatis) ke sistem wms.daysheet.id yang sudah terhubung ke Supabase dan Cloudflare Workers.

1. DATABASE (Supabase):
Gunakan 3 tabel berikut (sudah tersedia/buatkan migrasi SQL-nya):
- `fimo_pro_config` (id=1, enabled, currency, price_idr, original_price_idr, is_pay_what_you_want, min_price_idr, suggested_price_idr, promo_badge, promo_note, checkout_url, support_url, updated_at)
- `fimo_pro_orders` (id, order_ref, install_id, email, display_name, expected_amount_idr, status, created_at, paid_at)
- `fimo_pro_licenses` (id, license_code, email, paid_amount, currency, source, lynk_ref_id, lynk_block_id, bound_install_ids, max_devices, status, notes, activated_at, last_verified_at, created_at)

2. ENVIRONMENT SECRETS (Cloudflare Worker Secrets - JANGAN hardcode di kode):
- `LYNK_API_KEY`
- `LYNK_MERCHANT_KEY`
- `LYNK_POOL_BLOCK_ID` (contoh: `ooqwjdz4jp53`)

3. PUBLIC API ENDPOINTS (dengan header CORS aman untuk web/mobile):
- `GET /api/public/fimo/pro-config`
  Ambil baris `id = 1` dari `fimo_pro_config` dan kembalikan JSON:
  `{ enabled, currency, price_idr, original_price_idr, is_pay_what_you_want, min_price_idr, suggested_price_idr, promo_badge, promo_note, checkout_url, support_url }`.

- `POST /api/public/fimo/pro-checkout`
  Body: `{ install_id, email?, amount_idr?, display_name? }`.
  Buat `order_ref` unik (mis. `FIMO-ORD-XXXXXX`), simpan ke `fimo_pro_orders` (`status = 'pending'`), lalu ambil `checkout_url` dari `fimo_pro_config` (jika `email` ada, tambahkan query `?email=...` bila belum ada). Kembalikan `{ ok: true, checkout_url, order_ref, min_price_idr, suggested_price_idr }`.

- `POST /api/public/fimo/verify-pro`
  Body: `{ install_id, email?, license_code? }`.
  Cari di `fimo_pro_licenses` dengan `status = 'active'` berdasarkan:
  a) `upper(license_code) = upper(body.license_code)` jika `license_code` diisi, ATAU
  b) `lower(email) = lower(body.email)` jika `email` diisi, ATAU
  c) `body.install_id = ANY(bound_install_ids)` jika keduanya kosong.
  Jika ketemu:
  - Cek jika `install_id` belum ada di `bound_install_ids`: jika `array_length(bound_install_ids, 1) < max_devices`, tambahkan `install_id` ke `bound_install_ids`, update `last_verified_at = now()`. Jika penuh, balas `{ active: false, plan: "free", message: "Batas perangkat untuk lisensi ini sudah penuh (maks. 3 HP). Hubungi admin." }`.
  - Balas 200 JSON: `{ active: true, plan: "pro", license_code, email, paid_amount, activated_at, message: "Lisensi fimo Pro aktif seumur hidup!" }`.
  Jika tidak ketemu:
  - Balas 200 JSON: `{ active: false, plan: "free", message: "Pembayaran belum ditemukan. Pastikan email sama dengan yang dipakai saat bayar di Lynk.id atau masukkan kode lisensi Pro." }`.

4. WEBHOOK LYNK.ID:
- `POST /api/webhooks/lynk`
  - Verifikasi signature webhook Lynk.id menggunakan `env.LYNK_MERCHANT_KEY` (tolak HTTP 401 jika tidak valid).
  - Ambil payload pembayaran sukses (`event === 'payment.received'` atau status paid/settled): ekstrak `refId` (`lynk_ref_id`), email pembeli (`customer.email` / `email`), nominal bayar (`amount` / `grandTotal`), dan `blockId` (jika ada).
  - Jika `env.LYNK_POOL_BLOCK_ID` di-set dan payload menyertakan block/product ID, pastikan cocok (atau terima jika cocok dengan produk fimo Pro).
  - Cek `fimo_pro_config.min_price_idr`: jika `paid_amount < min_price_idr`, abaikan penerbitan Pro dan catat log.
  - Idempotent berdasarkan `lynk_ref_id`: jika belum ada di `fimo_pro_licenses`, generate kode acak `FIMO-XXXX-XXXX`, cari `fimo_pro_orders` terbaru dengan email sama (jika ada, masukkan `install_id`-nya ke `bound_install_ids` dan tandai order `status = 'paid'`), lalu insert ke `fimo_pro_licenses` (`status = 'active'`).
  - Balas 200 `{ ok: true }`.

5. HALAMAN ADMIN WMS (`/fimo-pro`, terlindungi login admin WMS):
- Tab 1: **Pengaturan Harga & Lynk.id** — form edit `fimo_pro_config` (toggle Aktif, toggle Mode Bayar Seikhlasnya / Pay What You Want, Harga Pro, Harga Coret/Original, Minimal Bayar IDR, Harga Saran IDR, Badge Promo, Catatan Promo, dan URL Produk Lynk.id).
- Tab 2: **Daftar Lisensi Pro** — tabel `fimo_pro_licenses` (cari by email/kode, tombol "+ Buat Lisensi Manual" untuk giveaway/transfer manual, tombol "Revoke / Aktifkan", dan tombol "Reset Perangkat").
- Tampilkan info Webhook URL siap salin: `https://wms.daysheet.id/api/webhooks/lynk`.
```

---

## 4. Langkah Sambungkan di Dashboard Lynk.id

1. Buka **Lynk.id → Settings → Integrations → Webhooks**.
2. Isi **Webhook URL** dengan:
   `https://wms.daysheet.id/api/webhooks/lynk`
3. Salin **Merchant Key / Webhook Secret** dari halaman Lynk.id tersebut, lalu pasang ke Cloudflare Worker WMS lewat:
   ```powershell
   npx wrangler secret put LYNK_MERCHANT_KEY
   ```
4. Buka halaman admin **`https://wms.daysheet.id/fimo-pro`**, tempel link produk Lynk.id kamu (`https://lynk.id/...`) ke kolom **Checkout URL**, atur **Minimal Bayar** & **Harga Saran**, lalu klik **Simpan**.
---

## 5. Update Integrasi Resmi **Lynk.id Open API (`https://api.lynk.id`)** — Auto-Checkout dari `LYNK_API_KEY` + `LYNK_POOL_BLOCK_ID` + Harga WMS

Berdasarkan OpenAPI resmi `https://api.lynk.id/openapi.yaml`:
- `POST https://api.lynk.id/v1/checkouts` menerima **`block_id`** (`LYNK_POOL_BLOCK_ID`) + **`bid_price`** (nominal dari **Harga Pro** di WMS untuk produk *Pay What You Want* min Rp 1) + **`payment_method`** (mis. `SP` untuk QRIS) + **`buyer.email`**, dengan header `Authorization: Bearer <LYNK_API_KEY>` & `Idempotency-Key`.
- Lynk.id otomatis mengembalikan `data.order_id` (= `refId` di webhook), `data.payment_url`, `data.qr_string` (QRIS), `data.va_number`, `data.total`, `data.grand_total`, dan `data.expires_at`.
- Jika API Key masih bertipe `link` (`403 CHECKOUT_NOT_ENABLED`), server otomatis fallback ke `GET https://api.lynk.id/v1/blocks/{LYNK_POOL_BLOCK_ID}` untuk mengambil `data.checkout_url` secara otomatis — **admin WMS tidak perlu mengisi Checkout URL manual lagi**.

### Prompt Update Siap Tempel untuk `wms.daysheet.id` (`System_Daysheet`)

```text
Upgrade endpoint fimo Pro di cloudflare-worker/index.ts dan halaman FimoProPage.tsx agar terhubung langsung ke Lynk.id Open API resmi (https://api.lynk.id) menggunakan LYNK_API_KEY + LYNK_POOL_BLOCK_ID + Harga Pro dari WMS (tanpa perlu isi Checkout URL manual):

1. UPDATE `POST /api/public/fimo/pro-checkout`:
   - Ambil konfigurasi dari `fimo_pro_config` (`price_idr`, `min_price_idr`, `is_pay_what_you_want`, `suggested_price_idr`).
   - Tentukan nominal `bidPrice`:
     - Jika mode Fixed Price (`!is_pay_what_you_want`): wajib pakai `config.price_idr`.
     - Jika mode PWYW (`is_pay_what_you_want`): pakai `body.amount_idr` bila valid (`>= min_price_idr`), selain itu pakai `config.suggested_price_idr || config.price_idr`.
   - Buat `order_ref` unik (`FIMO-ORD-...`) sebagai `Idempotency-Key`.
   - Jika `env.LYNK_API_KEY` dan `env.LYNK_POOL_BLOCK_ID` tersedia:
     a) Jika `body.email` valid (format email): panggil `POST https://api.lynk.id/v1/checkouts`
        Headers:
        - `Authorization: Bearer ${env.LYNK_API_KEY}`
        - `Content-Type: application/json`
        - `Idempotency-Key: ${order_ref}`
        Body:
        ```json
        {
          "block_id": "<env.LYNK_POOL_BLOCK_ID>",
          "quantity": 1,
          "bid_price": <bidPrice>,
          "payment_method": "<body.payment_method || 'SP'>",
          "buyer": {
            "email": "<buyerEmail>",
            "name": "<body.display_name || 'Pengguna fimo'>"
          }
        }
        ```
        - Jika status 201/200 (`data.payment_url` / `data.order_id`): simpan `lynk_order_id = data.order_id` ke `fimo_pro_orders`, lalu kembalikan:
          `{ ok: true, mode: "api", checkout_url: data.payment_url, order_ref, order_id: data.order_id, qr_string: data.qr_string || null, va_number: data.va_number || null, total: data.total, grand_total: data.grand_total, expires_at: data.expires_at }`.
        - Jika status 202 (`CHECKOUT_PENDING`): polling `GET https://api.lynk.id/v1/checkouts/${data.checkout_id}` 1-2x singkat (delay 1.5s) sebelum fallback.
     b) Jika `body.email` kosong ATAU Lynk mengembalikan `403 CHECKOUT_NOT_ENABLED` (API key bertipe `link`):
        Panggil `GET https://api.lynk.id/v1/blocks/${env.LYNK_POOL_BLOCK_ID}` dengan `Authorization: Bearer ${env.LYNK_API_KEY}` untuk mengambil `data.checkout_url` otomatis, lalu tambahkan query `?utm_source=fimo&utm_content=${order_ref}` (dan `&email=...` bila ada) agar webhook bisa mencocokkan order lewat `items[].utm_params.utm_content`.
   - Tambahkan juga endpoint publik `GET /api/public/fimo/payment-methods?amount=<idr>` yang mem-proxy `GET https://api.lynk.id/v1/payment-methods?amount=<idr>` agar APK dapat menampilkan pilihan metode bayar resmi (QRIS `SP`, VA, e-wallet) jika dibutuhkan.

2. UPDATE `POST /api/webhooks/lynk` sesuai spec resmi `https://api.lynk.id/openapi.yaml`:
   - Jika `payload.event === "test_event"` (tombol "Test URL" di dashboard Lynk.id yang dikirim tanpa signature): langsung balas HTTP 200 `{ ok: true, test: true }`.
   - Untuk `payment.received`:
     - Verifikasi `X-Lynk-Signature` dengan formula resmi: `sha256_hex(String(grandTotal) + String(refId) + String(message_id) + env.LYNK_MERCHANT_KEY)` (angka bulat tanpa `.0`, perbandingan constant-time).
     - Gunakan `totals.totalPrice` atau `totals.customerPay` (bukan hanya `grandTotal`, karena `grandTotal` bisa lebih kecil jika seller menanggung `convenienceFee`) saat membandingkan dengan `fimo_pro_config.min_price_idr`!
     - Cocokkan order secara berurutan:
       1) `fimo_pro_orders.lynk_order_id = data.message_data.refId`, ATAU
       2) `fimo_pro_orders.order_ref = items[0].utm_params.utm_content`, ATAU
       3) order pending terbaru dengan `lower(email) = lower(customer.email)`.
     - Ambil `install_id` dari order yang cocok, tandai order `paid`, dan terbitkan lisensi aktif di `fimo_pro_licenses` (idempotent by `lynk_ref_id = refId`).

3. UPDATE SQL & PANEL ADMIN `/fimo-pro`:
   - Tambah kolom opsional `lynk_order_id text null` (+ index) di tabel `fimo_pro_orders`.
   - Di tab Pengaturan Harga `/fimo-pro`, jadikan field **Checkout URL** bersifat opsional / otomatis dari `LYNK_POOL_BLOCK_ID` (tampilkan info badge `Otomatis via Lynk Open API (Block: ooqwjdz4jp53)` + status `LYNK_API_KEY Aktif`), sehingga admin cukup atur **Harga Pro (IDR)** saja!
```



---

## 6. Prompt Update Final — **Harga Asli, Harga Diskon (Coret), & Flash Sale** (Tanpa "Bayar Seikhlasnya")

Salin & tempel prompt ini ke proyek **`System_Daysheet` (`wms.daysheet.id`)**:

```text
Sederhanakan dan upgrade modul fimo Pro di `wms.daysheet.id` (SQL migrasi, `cloudflare-worker/index.ts`, dan `FimoProPage.tsx`) agar TIDAK ADA lagi mode/tulisan "Bayar Seikhlasnya" (PWYW) di UI — diganti dengan sistem Harga Asli + Harga Diskon (Coret) + Flash Sale berjadwal (seperti e-commerce). Di balik layar tetap memakai Lynk Open API (`LYNK_POOL_BLOCK_ID` + `bid_price`) agar nominal dinamis dari server otomatis dikunci ke QRIS/VA!

1. MIGRASI SQL SUPABASE (tambah kolom ke `public.fimo_pro_config`):
   - `discounted_price_idr integer null` (harga diskon / sale opsional; jika valid `< price_idr`, maka `price_idr` jadi harga coret dan `discounted_price_idr` jadi harga jual)
   - `flash_sale_enabled boolean not null default false`
   - `flash_sale_start_at timestamptz null`
   - `flash_sale_end_at timestamptz null`
   - `flash_sale_label text not null default 'Flash Sale End:'`
   (Tetap jaga kolom lama agar migrasi non-destruktif; set default `promo_note = 'Sekali bayar seumur hidup • Tanpa langganan bulanan.'` dan hapus kata "Pay What You Want / Bayar Seikhlasnya".)

2. HELPER HARGA EFEKTIF DI SERVER (`cloudflare-worker/index.ts`):
   Buat fungsi `resolveEffectiveProPricing(config, now = new Date())`:
   - `hasDiscount = config.discounted_price_idr > 0 && config.discounted_price_idr < config.price_idr`
   - `isFlashRunning = config.flash_sale_enabled && hasDiscount && (!config.flash_sale_start_at || now >= start) && (!config.flash_sale_end_at || now < end)`
   - Aturan 4 kondisi (WAJIB PERSIS):
     1) `flash_sale_enabled === false` & `hasDiscount`:
        -> `effective_price_idr = discounted_price_idr`, `strike_price_idr = price_idr`, `is_discount_active = true`, `is_flash_sale_active = false`.
     2) `flash_sale_enabled === true` & `isFlashRunning === true`:
        -> `effective_price_idr = discounted_price_idr`, `strike_price_idr = price_idr`, `is_discount_active = true`, `is_flash_sale_active = true`.
     3) `flash_sale_enabled === true` & `isFlashRunning === false` (sudah habis `now >= end` atau belum mulai):
        -> `effective_price_idr = price_idr` (HARGA ASLI, bukan discounted!), `strike_price_idr = null` (TIDAK ADA HARGA CORET), `is_discount_active = false`, `is_flash_sale_active = false`.
     4) Jika setelah habis admin mematikan toggle `flash_sale_enabled = false`, otomatis kembali ke kondisi (1) sehingga harga diskon + coret muncul lagi!

3. UPDATE ENDPOINT WORKER:
   - `GET /api/public/fimo/pro-config`:
     Kembalikan JSON lengkap:
     `{ enabled, currency, price_idr, discounted_price_idr, effective_price_idr, strike_price_idr, is_discount_active, flash_sale_enabled, flash_sale_start_at, flash_sale_end_at, flash_sale_label, is_flash_sale_active, promo_badge, promo_note, checkout_url, support_url }`.
     (Gunakan `Cache-Control: no-cache, max-age=15` agar pergantian Flash Sale langsung terasa real-time di APK.)
   - `POST /api/public/fimo/pro-checkout`:
     - JANGAN percaya nominal `body.amount_idr` dari client! Selalu hitung `bidPrice = resolveEffectiveProPricing(config).effective_price_idr` langsung di server.
     - Kirim `bid_price: bidPrice` ke `POST https://api.lynk.id/v1/checkouts` dengan `block_id: env.LYNK_POOL_BLOCK_ID` dan `payment_method: body.payment_method || "SQ"`.
     - Simpan `expected_amount_idr = bidPrice` & `lynk_order_id = data.order_id` di `fimo_pro_orders`.
   - `POST /api/webhooks/lynk`:
     - Saat memverifikasi `payment.received`, cek nominal bayar (`totals.totalPrice` / `totals.customerPay`) >= `order.expected_amount_idr` (jika order ketemu) atau >= `resolveEffectiveProPricing(config).effective_price_idr`.

4. UPDATE UI PANEL ADMIN `/fimo-pro` (`FimoProPage.tsx`):
   - HAPUS toggle "Mode Bayar Seikhlasnya (PWYW)", HAPUS input "Minimal Bayar (IDR)", dan HAPUS input "Harga Saran / Suggested (IDR)".
   - Cukup tampilkan form yang super bersih:
     a) **Price (Harga Asli)** (contoh: `Rp 125.000` — otomatis tampil dicoret bila `Sale / Discounted Price` diisi & aktif) + **Currency** (`IDR — Rupiah`).
     b) **Sale / Discounted Price (Opsional)** (contoh: `Rp 99.500` — tampil badge otomatis `Hemat 20% (Rp 99.500)` saat `< price_idr`).
     c) **Card Flash Sale** dengan toggle ON/OFF:
        - `Start date` (`datetime-local`) & `End date` (`datetime-local`)
        - `Countdown Preview` real-time dengan banner gradien oranye-merah (🔥 label bisa diedit mis. `Flash Sale End:` + kotak jam `00 : 00 : 00` + badge status `Flash Sale aktif` / `Flash Sale berakhir` / `Terjadwal`).
     d) **Live Preview Kartu APK** di kanan: menunjukkan persis apa yang dilihat user APK saat ini (harga besar + harga coret + badge Hemat % + countdown Flash Sale jika aktif, atau harga asli tanpa coret jika Flash Sale sudah selesai).
```


---

## 7. Prompt Tambahan — **Statistik Perangkat Terinstall (`device-sync`) 1 Pintu Lewat `wms.daysheet.id`**

Salin & tempel prompt ini ke proyek **`System_Daysheet` (`wms.daysheet.id`)** agar APK **tidak perlu membawa kredensial Supabase sama sekali** dan seluruh perangkat terinstall (Free vs Pro, merek HP, Sub Versi) tampil langsung di panel `/fimo-pro`:

```text
Tambahkan pencatatan statistik perangkat terinstall APK fimo by daysheet melalui 1 pintu aman `POST /api/public/fimo/device-sync` di `wms.daysheet.id` (sehingga APK tidak perlu menyimpan SUPABASE_URL maupun SUPABASE_ANON_KEY sama sekali):

1. MIGRASI SQL SUPABASE (`0013_fimo_device_installs.sql`):
   ```sql
   create table if not exists public.fimo_device_installs (
     install_id text primary key,
     platform text not null default 'android',
     brand text null,
     model text null,
     os_version text null,
     app_version text not null default '1.1.0',
     build_number text not null default '0',
     sub_version text not null default '0001',
     plan_tier text not null default 'free', -- free | pro
     first_seen_at timestamptz not null default now(),
     last_seen_at timestamptz not null default now()
   );

   create index if not exists idx_fimo_device_installs_last_seen
     on public.fimo_device_installs (last_seen_at desc);
   create index if not exists idx_fimo_device_installs_plan
     on public.fimo_device_installs (plan_tier);

   alter table public.fimo_device_installs enable row level security;
   ```
   (Dengan RLS aktif tanpa policy anon, hanya Cloudflare Worker WMS memakai Service Role Key yang bisa mengakses tabel ini.)

2. ENDPOINT WORKER (`cloudflare-worker/index.ts`):
   - `POST /api/public/fimo/device-sync` (CORS `*`):
     - Body JSON: `{ install_id, platform, brand, model, os_version, app_version, build_number, sub_version, plan_tier }`.
     - Validasi `install_id` non-kosong (maks 64 karakter) dan sanitasi panjang semua field string.
     - Cek apakah `install_id` terdaftar di `fimo_pro_licenses` dengan `status = 'active'` (`install_id = ANY(bound_install_ids)`): jika iya, set `plan_tier = 'pro'`; jika tidak, pakai `body.plan_tier === 'pro' ? 'pro' : 'free'`.
     - Upsert ke `public.fimo_device_installs` (`on_conflict=install_id`) dengan memperbarui `platform, brand, model, os_version, app_version, build_number, sub_version, plan_tier, last_seen_at = now()` tanpa menimpa `first_seen_at`.
     - Balas 200 `{ ok: true }`.
   - `GET /api/admin/fimo/devices` (khusus role `master`, sama seperti `/api/admin/fimo/pro-*`):
     - Kembalikan ringkasan `{ total_devices, pro_devices, free_devices, active_24h, items: [...] }` diurutkan dari `last_seen_at DESC` (batas 200 baris, dukung query `?q=` & `?plan=free|pro`).

3. UPDATE PANEL ADMIN `/fimo-pro` (`FimoProPage.tsx`):
   - Tambah Tab 3: **Perangkat Terinstall** — tampilkan ringkasan KPI (Total Install, Pengguna Pro, Pengguna Free, Aktif 24 Jam) dan tabel daftar perangkat (Install ID ringkas, Merek & Model HP, OS, Versi/Sub Versi, Badge Free/Pro, & Terakhir Aktif).
```


---

## 8. Prompt Update — **Aktivasi Khusus Kode Lisensi (`FIMO-XXXX-XXXX`) & Lisensi Pro Gratis Admin**

Salin & tempel prompt ini ke proyek **`System_Daysheet` (`wms.daysheet.id`)**:

```text
Perketat aturan aktivasi fimo Pro di `cloudflare-worker/index.ts` dan sempurnakan tombol Buat Lisensi Manual di `FimoProPage.tsx`:

1. UPDATE `POST /api/public/fimo/verify-pro` (HANYA KODE LISENSI untuk pemulihan / ganti HP / install ulang):
   - Jika `body.license_code` diisi:
     - Cari HANYA di `fimo_pro_licenses` dengan `upper(license_code) = upper(body.license_code)` dan `status = 'active'`.
     - Jika ketemu: cek kuota `max_devices` (default 3 HP), bind `body.install_id` ke `bound_install_ids`, update `last_verified_at = now()`, lalu balas `{ active: true, plan: "pro", license_code, email, paid_amount, activated_at, message: "Lisensi fimo Pro aktif seumur hidup!" }`.
     - Jika tidak ketemu: balas `{ active: false, plan: "free", message: "Kode lisensi tidak ditemukan atau tidak aktif. Periksa kembali kode lisensi Pro kamu (FIMO-XXXX-XXXX) atau hubungi admin." }`.
   - Jika `body.license_code` KOSONG (khusus auto-cek 5 detik sesaat setelah user membuat pembayaran QRIS/VA baru di APK):
     - JANGAN cari lisensi lama milik orang lain berdasarkan `body.email` saja!
     - Hanya periksa:
       a) lisensi aktif yang `body.install_id = ANY(bound_install_ids)`, ATAU
       b) order pending di `fimo_pro_orders` milik `body.install_id` tersebut (`install_id = body.install_id AND status = 'pending' AND lynk_order_id IS NOT NULL`), lalu poll `GET https://api.lynk.id/v1/orders/${order.lynk_order_id}` — jika `PAID`, langsung terbitkan lisensi `FIMO-XXXX-XXXX` yang terikat ke `body.install_id` tersebut dan kembalikan `{ active: true, plan: "pro", license_code, ... }`.

2. SEMPURNAKAN MODAL "+ Buat Lisensi Manual" di `FimoProPage.tsx` (Untuk Lisensi Pro Gratis Tanpa Bayar):
   - Buat modal super ringkas untuk menerbitkan lisensi Pro gratis/komplimen dari admin:
     - Field **Nama / Catatan Penerima** (opsional, mis. "Giveaway IG / Teman / Pembeli WA")
     - Field **Email** (opsional, boleh dikosongkan!)
     - Field **Nominal Bayar (IDR)** default **`0`** (tampil label *"0 = Gratis / Komplimen Admin"*)
     - Field **Maks. Perangkat** default **`3`**
   - Saat disimpan: insert ke `fimo_pro_licenses` dengan `source = 'admin_manual'`, `paid_amount = 0` (atau sesuai input), `status = 'active'`, dan kode acak unik `FIMO-XXXX-XXXX`.
   - Setelah berhasil dibuat (dan di setiap baris tabel Daftar Lisensi Pro), sediakan 2 tombol 1-klik:
     - **Salin Kode** (`FIMO-XXXX-XXXX`)
     - **Salin Pesan WA** (menyalin teks ramah siap kirim ke pembeli/penerima berisi Kode Lisensi + 3 langkah aktivasi di APK fimo by daysheet).
```
