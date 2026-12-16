@echo off
title Simple Financial Planner - Live Web Preview (localhost:8080)
set PUB_CACHE=D:\dev\.pub-cache
set PATH=D:\dev\flutter\bin;%PATH%
echo Menyalakan Live Preview di http://localhost:8080 ...
echo Buka di panel kanan IDE: Ctrl+Shift+P -> "Simple Browser: Show" -> http://localhost:8080
echo Tekan "r" untuk Hot Reload atau "R" untuk Hot Restart setelah edit kode.
if exist "env.local.json" (
  flutter run -d web-server --web-port=8080 --web-hostname=127.0.0.1 --dart-define-from-file=env.local.json
) else (
  flutter run -d web-server --web-port=8080 --web-hostname=127.0.0.1
)
