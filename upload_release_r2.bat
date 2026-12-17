@echo off
title Upload APK & version.json ke Cloudflare R2 (fimo by daysheet)
set R2_BUCKET=fimo-releases

echo ============================================================
echo   Upload Release fimo by daysheet ke Cloudflare R2
echo   Bucket : %R2_BUCKET%
echo   Domain : https://dl.daysheet.id/fimo/
echo ============================================================
echo.

where wrangler >nul 2>&1
if errorlevel 1 (
  echo [INFO] Wrangler belum terpasang global, menjalankan lewat npx...
  set WRANGLER_CMD=npx wrangler
) else (
  set WRANGLER_CMD=wrangler
)

echo [1/4] Mengunggah arm64-v8a APK...
%WRANGLER_CMD% r2 object put "%R2_BUCKET%/fimo/simple-financial-planner-v1.1.0-arm64-v8a.apk" --file "release\simple-financial-planner-v1.1.0-arm64-v8a.apk" --content-type "application/vnd.android.package-archive" --remote
if errorlevel 1 goto :fail

echo [2/4] Mengunggah armeabi-v7a APK...
%WRANGLER_CMD% r2 object put "%R2_BUCKET%/fimo/simple-financial-planner-v1.1.0-armeabi-v7a.apk" --file "release\simple-financial-planner-v1.1.0-armeabi-v7a.apk" --content-type "application/vnd.android.package-archive" --remote
if errorlevel 1 goto :fail

echo [3/4] Mengunggah universal APK...
%WRANGLER_CMD% r2 object put "%R2_BUCKET%/fimo/simple-financial-planner.apk" --file "release\simple-financial-planner.apk" --content-type "application/vnd.android.package-archive" --remote
if errorlevel 1 goto :fail

echo [4/4] Mengunggah version.json (no-cache)...
%WRANGLER_CMD% r2 object put "%R2_BUCKET%/fimo/version.json" --file "docs\version_r2_template.json" --content-type "application/json; charset=utf-8" --cache-control "no-cache, max-age=60" --remote
if errorlevel 1 goto :fail

echo.
echo [SUKSES] Seluruh file APK dan version.json sudah live di Cloudflare R2!
echo Cek manifest: https://dl.daysheet.id/fimo/version.json
pause
exit /b 0

:fail
echo.
echo [GAGAL] Pastikan sudah login Cloudflare (wrangler login) dan bucket "%R2_BUCKET%" sudah dibuat.
pause
exit /b 1
