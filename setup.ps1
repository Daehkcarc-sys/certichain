# CertiChain - one-time setup on Windows (PowerShell). Run from the certichain folder:
#   powershell -ExecutionPolicy Bypass -File .\setup.ps1
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

Write-Host "1/3 Blockchain (Hardhat)..." -ForegroundColor Cyan
Set-Location "$root\blockchain"
npm install

Write-Host "2/3 Backend (Python venv)..." -ForegroundColor Cyan
Set-Location "$root\backend"
if (-not (Test-Path .venv)) { python -m venv .venv }
.\.venv\Scripts\python -m pip install --upgrade pip
.\.venv\Scripts\pip install -r requirements.txt
if (-not (Test-Path .env)) { Copy-Item .env.example .env }

Write-Host "3/3 Mobile (Flutter packages)..." -ForegroundColor Cyan
Set-Location "$root\mobile"
flutter pub get

Set-Location $root
Write-Host "Setup done. Next: .\start-demo.ps1" -ForegroundColor Green
