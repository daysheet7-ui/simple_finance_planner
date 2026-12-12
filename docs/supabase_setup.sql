-- ============================================================================
-- Simple Financial Planner - Supabase Device Telemetry Setup
-- Jalankan script ini di Supabase Dashboard -> SQL Editor -> New Query -> Run
--
-- Catatan Privasi:
-- Tabel ini HANYA menyimpan metadata teknis device saat user online.
-- Seluruh data keuangan (transaksi, saldo, saving, budget) tetap 100% LOKAL
-- di SQLite perangkat masing-masing dan TIDAK pernah dikirim ke Supabase.
-- ============================================================================

create table if not exists public.device_installs (
  install_id uuid primary key,
  platform text not null,
  brand text,
  model text,
  os_version text,
  app_version text not null,
  build_number text not null,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

-- Index untuk memudahkan monitoring versi dan aktivitas terbaru di Dashboard
create index if not exists idx_device_installs_last_seen
  on public.device_installs (last_seen_at desc);

create index if not exists idx_device_installs_platform
  on public.device_installs (platform);

-- Aktifkan Row Level Security (RLS)
alter table public.device_installs enable row level security;

-- Hapus policy lama jika re-run script
drop policy if exists "Allow anon insert device install" on public.device_installs;
drop policy if exists "Allow anon update own device install" on public.device_installs;

-- Policy: Aplikasi (anon key) BOLEH mencatat device baru (INSERT)
create policy "Allow anon insert device install"
  on public.device_installs
  for insert
  to anon
  with check (true);

-- Policy: Aplikasi (anon key) BOLEH memperbarui last_seen_at & app_version (UPDATE)
-- Menggunakan RPC aman di bawah lebih disarankan agar anon tidak perlu SELECT.
create or replace function public.register_device_install(
  p_install_id uuid,
  p_platform text,
  p_brand text,
  p_model text,
  p_os_version text,
  p_app_version text,
  p_build_number text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.device_installs (
    install_id,
    platform,
    brand,
    model,
    os_version,
    app_version,
    build_number,
    first_seen_at,
    last_seen_at
  )
  values (
    p_install_id,
    p_platform,
    p_brand,
    p_model,
    p_os_version,
    p_app_version,
    p_build_number,
    now(),
    now()
  )
  on conflict (install_id) do update
  set
    platform = excluded.platform,
    brand = excluded.brand,
    model = excluded.model,
    os_version = excluded.os_version,
    app_version = excluded.app_version,
    build_number = excluded.build_number,
    last_seen_at = now();
end;
$$;

-- Izinkan role anon memanggil fungsi RPC register_device_install
-- Dengan cara ini, anon TIDAK punya izin SELECT ke tabel device_installs,
-- sehingga daftar device user lain 100% aman dan hanya bisa dilihat di Dashboard Supabase kamu.
revoke all on public.device_installs from anon;
grant execute on function public.register_device_install(uuid, text, text, text, text, text, text) to anon;
