# ==============================================================================
# Start Offline Stack (Run on an AIR-GAPPED / OFFLINE Windows server)
# Loads Docker images from .\offline-bundle\ai-stack-images.tar if present,
# ensures a secure JWT_SECRET in .env, and starts services without internet.
# Usage:
#   .\scripts\start-offline.ps1 [-Gpu]
# ==============================================================================

param(
    [switch]$Gpu
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")

$RootDir = Split-Path -Parent $PSScriptRoot
Set-Location $RootDir

Assert-DockerRunning

$dirs = @("data\ollama", "data\anythingllm\storage", "data\anythingllm\hotdir", "data\anythingllm\outputs")
foreach ($d in $dirs) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

if (-not (Test-Path ".env")) {
    Write-Host "[INFO] Creating .env from .env.example..." -ForegroundColor Cyan
    Copy-Item ".env.example" ".env"
}

$envContent = Get-Content ".env" -Raw
if ($envContent -match "CHANGE_ME_TO_A_SECURE_RANDOM_STRING") {
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $randomSecret = ($bytes | ForEach-Object { $_.ToString("x2") }) -join ""
    $envContent = $envContent -replace "CHANGE_ME_TO_A_SECURE_RANDOM_STRING_AT_LEAST_32_CHARS", $randomSecret
    Set-Content ".env" $envContent -NoNewline
    Write-Host "[INFO] Generated a new random JWT_SECRET in .env." -ForegroundColor Cyan
}

$TarPath = "offline-bundle\ai-stack-images.tar"
if (Test-Path $TarPath) {
    Write-Host "[1/2] Loading offline Docker images from $TarPath..." -ForegroundColor Green
    Invoke-Docker @("load", "-i", $TarPath)
} else {
    Write-Host "[INFO] $TarPath not found; assuming Docker images are already loaded locally." -ForegroundColor Yellow
}

Write-Host "[2/2] Starting AnythingLLM + Ollama stack..." -ForegroundColor Green
if ($Gpu) {
    Invoke-Docker @("compose", "-f", "docker-compose.yml", "-f", "docker-compose.gpu.yml", "up", "-d", "--pull", "never")
} else {
    Invoke-Docker @("compose", "-f", "docker-compose.yml", "up", "-d", "--pull", "never")
}

$envMap = Read-DotEnv ".env"
$port = if ($envMap["ANYTHINGLLM_PORT"]) { $envMap["ANYTHINGLLM_PORT"] } else { "3001" }

Write-Host ""
Write-Host "[DONE] Stack is running offline." -ForegroundColor Green
Write-Host "UI URL: http://localhost:$port"
Write-Host "Check loaded models with: docker exec enterprise-ollama ollama list"
