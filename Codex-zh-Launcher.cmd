@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "try { irm https://gitee.com/zhenglei410/codex-i18n-cache-seeder/raw/main/codex-zh-launch.ps1 | iex } catch { exit 1 }"
if errorlevel 1 pause
