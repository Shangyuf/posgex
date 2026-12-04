@echo off
chcp 65001 >nul
title POSGEX 执行端

net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -Command "Start-Process '%~f0' -Verb RunAs"
  exit /b
)

cd /d %USERPROFILE%
echo 正在下载执行端...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; curl.exe -sL -o agent.ps1 https://raw.githubusercontent.com/Shangyuf/posgex/main/agent.ps1"

if not exist agent.ps1 (
  echo 下载失败，检查网络后重试
  pause & exit /b
)
for %%A in (agent.ps1) do if %%~zA LSS 1000 (
  echo 下载异常（文件太小），重试
  pause & exit /b
)

netsh advfirewall firewall delete rule name="posgex" >nul 2>&1
netsh advfirewall firewall add rule name="posgex" dir=in action=allow protocol=TCP localport=8000 >nul

echo.
echo ============================================
echo   本机 IP（把这个发到手机）：
ipconfig | findstr /i "IPv4"
echo ============================================
echo   口令：posgex2026    端口：8000
echo   保持本窗口开着，关闭即停止
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File .\agent.ps1 -Token posgex2026 -Port 8000
pause
