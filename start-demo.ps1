# CertiChain - start the whole demo on Windows (PowerShell):
#   powershell -ExecutionPolicy Bypass -File .\start-demo.ps1
# Opens two windows (blockchain node, API), deploys the contract and seeds demo data.
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

# IP the phones use to reach this PC, also written into QR codes.
# 1) Windows mobile hotspot is on -> always 192.168.137.1 (phones joined the PC's own hotspot)
# 2) otherwise the adapter that has a default gateway (real Wi-Fi/Ethernet), never WSL/VirtualBox/VPN
# Override: $env:DEMO_IP = "x.x.x.x" before running this script.
$ip = $env:DEMO_IP
if (-not $ip) {
    $ip = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
           Where-Object { $_.IPAddress -eq "192.168.137.1" } | Select-Object -First 1).IPAddress
}
if (-not $ip) {
    $ip = (Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq "Up" } |
           Select-Object -First 1).IPv4Address.IPAddress
}
if (-not $ip) { $ip = "localhost" }
$env:PUBLIC_BASE_URL = "http://${ip}:8000"

Write-Host "1/4 Starting a fresh local blockchain (Hardhat node)..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$root\blockchain'; npx hardhat node --hostname 0.0.0.0"
do { Start-Sleep -Seconds 2 } until (Test-NetConnection 127.0.0.1 -Port 8545 -InformationLevel Quiet -WarningAction SilentlyContinue)

Write-Host "2/4 Deploying CertiChain.sol and accrediting the universities..." -ForegroundColor Cyan
Set-Location "$root\blockchain"
npx hardhat run scripts/deploy.js --network localhost

Write-Host "3/4 Seeding demo diplomas (anchored on the chain)..." -ForegroundColor Cyan
Set-Location "$root\backend"
.\.venv\Scripts\python -m app.seed

Write-Host "4/4 Starting the API on http://${ip}:8000 ..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$root\backend'; `$env:PUBLIC_BASE_URL='$env:PUBLIC_BASE_URL'; .\.venv\Scripts\uvicorn app.main:app --host 0.0.0.0 --port 8000"

Set-Location $root
Write-Host ""
Write-Host "Ready." -ForegroundColor Green
Write-Host "  API docs        : http://localhost:8000/docs"
Write-Host "  Android emulator: server address http://10.0.2.2:8000 (default)"
Write-Host "  Real phone      : set the server address to http://${ip}:8000 in the app settings"
Write-Host "  Run the app     : cd mobile; flutter run"
Write-Host "  Demo password   : demo1234"
