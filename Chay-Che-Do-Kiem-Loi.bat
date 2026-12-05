@echo off
cd /d "%~dp0"
echo Dang chay PC Toolkit o che do kiem loi (hien cua so PowerShell)...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PCToolkit.ps1" -DebugMode
pause
