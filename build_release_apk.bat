@echo off
title Build Signed Release APK - Simple Financial Planner
set JAVA_HOME=D:\dev\jdk-17
set ANDROID_HOME=D:\dev\android-sdk
set ANDROID_SDK_ROOT=D:\dev\android-sdk
set PUB_CACHE=D:\dev\.pub-cache
set GRADLE_USER_HOME=D:\dev\.gradle
set PATH=D:\dev\flutter\bin;D:\dev\jdk-17\bin;D:\dev\android-sdk\platform-tools;%PATH%

set DART_DEFINE_ARG=
if exist "env.local.json" (
  echo [INFO] Memuat konfigurasi lokal dari env.local.json (gitignored)...
  set DART_DEFINE_ARG=--dart-define-from-file=env.local.json
) else (
  echo [INFO] env.local.json tidak ditemukan, build menggunakan konfigurasi default.
)

echo Membangun Release APK teroptimasi (R8 + Legacy JNI Compression + Dart Obfuscate)...
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols %DART_DEFINE_ARG%
if errorlevel 1 (
  echo [ERROR] Build APK split-per-abi gagal!
  pause
  exit /b 1
)

flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols %DART_DEFINE_ARG%
if errorlevel 1 (
  echo [ERROR] Build APK universal gagal!
  pause
  exit /b 1
)

if not exist "release" mkdir "release"
copy /Y "build\app\outputs\flutter-apk\app-release.apk" "release\simple-financial-planner.apk" >nul
copy /Y "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk" "release\simple-financial-planner-v1.1.0-arm64-v8a.apk" >nul
copy /Y "build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk" "release\simple-financial-planner-v1.1.0-armeabi-v7a.apk" >nul

echo.
echo [SUKSES] APK Release tersimpan di folder release\
echo Jalankan update_release_github.bat jika ingin mengunggah ke GitHub Release.
pause
