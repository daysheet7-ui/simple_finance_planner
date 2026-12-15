@echo off
title Update Aset APK di GitHub Release v1.1.0 (Tanpa Naik Versi)
set GH_EXE=D:\dev\gh\bin\gh.exe

"%GH_EXE%" auth status >nul 2>&1
if errorlevel 1 (
  echo Login sekali ke GitHub via browser untuk izin upload aset Release...
  "%GH_EXE%" auth login --web -h github.com
  if errorlevel 1 exit /b 1
)

echo Mengganti file APK pada GitHub Release v1.1.0 (--clobber)...
"%GH_EXE%" release upload v1.1.0 ^
  "release\simple-financial-planner.apk" ^
  "release\simple-financial-planner-v1.1.0-arm64-v8a.apk" ^
  "release\simple-financial-planner-v1.1.0-armeabi-v7a.apk" ^
  --clobber -R daysheet7-ui/simple_finance_planner

echo Selesai! File APK di GitHub Release v1.1.0 sudah diperbarui.
pause
