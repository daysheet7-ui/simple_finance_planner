@echo off
setlocal enabledelayedexpansion
title Run fimo by daysheet - Android Emulator (Pixel_Preview)

cd /d "%~dp0"
set JAVA_HOME=D:\dev\jdk-17
set ANDROID_HOME=D:\dev\android-sdk
set ANDROID_SDK_ROOT=D:\dev\android-sdk
set ANDROID_USER_HOME=D:\dev\.android
set ANDROID_AVD_HOME=D:\dev\.android\avd
set PUB_CACHE=D:\dev\.pub-cache
set GRADLE_USER_HOME=D:\dev\.gradle
set PATH=D:\dev\flutter\bin;D:\dev\jdk-17\bin;D:\dev\android-sdk\platform-tools;D:\dev\android-sdk\emulator;%PATH%

set EMU_NAME=Pixel_Preview
set DART_DEFINE_ARG=
if exist "env.local.json" (
  echo [INFO] Memuat konfigurasi lokal dari env.local.json...
  set DART_DEFINE_ARG=--dart-define-from-file=env.local.json
)

set TARGET_EMU=
for /f "tokens=1,2" %%a in ('adb devices') do (
  if "%%b"=="device" (
    echo %%a | findstr /b "emulator-" >nul
    if not errorlevel 1 set TARGET_EMU=%%a
  )
)

if "%TARGET_EMU%"=="" (
  echo [INFO] Menyalakan Android Emulator ^(%EMU_NAME%^)...
  start "" "D:\dev\android-sdk\emulator\emulator.exe" -avd %EMU_NAME% -no-snapshot-load -gpu host
  echo [INFO] Menunggu emulator tersambung ke ADB...
  adb wait-for-device
  echo [INFO] Menunggu Android selesai booting...
  :wait_boot
  for /f "delims=" %%s in ('adb shell getprop sys.boot_completed 2^>nul') do set BOOT_STATE=%%s
  if not "!BOOT_STATE!"=="1" (
    timeout /t 2 /nobreak >nul
    goto wait_boot
  )
  for /f "tokens=1,2" %%a in ('adb devices') do (
    if "%%b"=="device" (
      echo %%a | findstr /b "emulator-" >nul
      if not errorlevel 1 set TARGET_EMU=%%a
    )
  )
)

echo [INFO] Menjalankan fimo di %TARGET_EMU% ^(tekan r = Hot Reload, R = Hot Restart, q = Keluar^)...
flutter run -d %TARGET_EMU% %DART_DEFINE_ARG%
pause
