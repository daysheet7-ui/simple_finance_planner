@echo off
title Upload APK & version.json ke Cloudflare R2 (wms.daysheet.id)
set R2_BUCKET=fimo-releases

echo ============================================================
echo   Upload Release fimo by daysheet ke Cloudflare R2
echo   Bucket   : %R2_BUCKET%
echo   Manifest : https://wms.daysheet.id/api/public/fimo/version.json
echo   APK URLs : https://wms.daysheet.id/fimo-media/releases/
echo ============================================================
echo.

where wrangler >nul 2>&1
if errorlevel 1 (
  echo [INFO] Menjalankan Wrangler via npx...
  set WRANGLER_CMD=npx --yes wrangler
) else (
  set WRANGLER_CMD=wrangler
)

echo [1/5] Mengunggah arm64-v8a APK ke releases/...
call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/simple-financial-planner-v1.1.0-arm64-v8a.apk" --file "release\simple-financial-planner-v1.1.0-arm64-v8a.apk" --content-type "application/vnd.android.package-archive" --cache-control "public, max-age=3600" --remote
if errorlevel 1 goto :fail

echo [2/5] Mengunggah armeabi-v7a APK ke releases/...
call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/simple-financial-planner-v1.1.0-armeabi-v7a.apk" --file "release\simple-financial-planner-v1.1.0-armeabi-v7a.apk" --content-type "application/vnd.android.package-archive" --cache-control "public, max-age=3600" --remote
if errorlevel 1 goto :fail

echo [3/5] Mengunggah universal APK ke releases/...
call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/simple-financial-planner.apk" --file "release\simple-financial-planner.apk" --content-type "application/vnd.android.package-archive" --cache-control "public, max-age=3600" --remote
if errorlevel 1 goto :fail

if exist "release\fimo-v1.1.0-ios-unsigned.ipa" (
  echo [3b/5] Mengunggah iOS Unsigned IPA ke releases/...
  call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/fimo-v1.1.0-ios-unsigned.ipa" --file "release\fimo-v1.1.0-ios-unsigned.ipa" --content-type "application/octet-stream" --cache-control "public, max-age=3600" --remote
)

echo [4/5] Mengunggah panduan PDF & contoh SQLite ke releases/...
if exist "docs\Panduan_Penggunaan_fimo_by_daysheet.pdf" (
  call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/Panduan_Penggunaan_fimo_by_daysheet.pdf" --file "docs\Panduan_Penggunaan_fimo_by_daysheet.pdf" --content-type "application/pdf" --cache-control "public, max-age=3600" --remote
)
if exist "docs\fimo_contoh_data_lengkap.sqlite" (
  call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/releases/fimo_contoh_data_lengkap.sqlite" --file "docs\fimo_contoh_data_lengkap.sqlite" --content-type "application/octet-stream" --cache-control "public, max-age=3600" --remote
)

echo [5/5] Mengunggah fimo/version.json (no-cache)...
call %WRANGLER_CMD% r2 object put "%R2_BUCKET%/fimo/version.json" --file "docs\version_r2_template.json" --content-type "application/json; charset=utf-8" --cache-control "no-cache, max-age=60" --remote
if errorlevel 1 goto :fail

echo.
echo [SUKSES] Seluruh file APK dan version.json sudah live di Cloudflare R2!
echo - Manifest : https://wms.daysheet.id/api/public/fimo/version.json
echo - ARM64    : https://wms.daysheet.id/fimo-media/releases/simple-financial-planner-v1.1.0-arm64-v8a.apk
echo - ARM32    : https://wms.daysheet.id/fimo-media/releases/simple-financial-planner-v1.1.0-armeabi-v7a.apk
echo - Universal: https://wms.daysheet.id/fimo-media/releases/simple-financial-planner.apk
pause
exit /b 0

:fail
echo.
echo [GAGAL] Pastikan sudah login Cloudflare sekali lewat: npx wrangler login
pause
exit /b 1
