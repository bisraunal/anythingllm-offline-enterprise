# ==============================================================================
# Prepare Offline Bundle (Run on an INTERNET-CONNECTED Windows machine)
# Pulls Docker images, downloads selected Ollama models into .\data\ollama,
# and exports Docker images to .\offline-bundle\ai-stack-images.tar.
# ==============================================================================

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")

$RootDir = Split-Path -Parent $PSScriptRoot
Set-Location $RootDir

Assert-DockerRunning

if (-not (Test-Path ".env")) {
    Write-Host "[INFO] .env not found, copying from .env.example..." -ForegroundColor Cyan
    Copy-Item ".env.example" ".env"
}

$envMap = Read-DotEnv ".env"
$OllamaImage = if ($envMap["OLLAMA_IMAGE"]) { $envMap["OLLAMA_IMAGE"] } else { "ollama/ollama:latest" }
$AnythingLLMImage = if ($envMap["ANYTHINGLLM_IMAGE"]) { $envMap["ANYTHINGLLM_IMAGE"] } else { "mintplexlabs/anythingllm:latest" }
$LlmModel = if ($envMap["OLLAMA_MODEL_PREF"]) { $envMap["OLLAMA_MODEL_PREF"] } else { "qwen2.5:7b" }
$EmbeddingModel = if ($envMap["EMBEDDING_MODEL_PREF"]) { $envMap["EMBEDDING_MODEL_PREF"] } else { "nomic-embed-text" }

$dirs = @("offline-bundle", "data\ollama", "data\anythingllm\storage", "data\anythingllm\hotdir", "data\anythingllm\outputs")
foreach ($d in $dirs) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

Write-Host "[1/4] Pulling Docker images..." -ForegroundColor Green
Invoke-Docker @("pull", $OllamaImage)
Invoke-Docker @("pull", $AnythingLLMImage)

Write-Host "[2/4] Saving Docker images to offline-bundle\ai-stack-images.tar..." -ForegroundColor Green
Invoke-Docker @("save", "-o", "offline-bundle\ai-stack-images.tar", $OllamaImage, $AnythingLLMImage)

Write-Host "[3/4] Starting temporary Ollama container to download models..." -ForegroundColor Green
$TempContainer = "enterprise-ollama-prep"
Remove-ContainerIfExists -Name $TempContainer

$OllamaDataPath = Join-Path $RootDir "data\ollama"
Invoke-Docker @("run", "-d", "--name", $TempContainer, "-v", "${OllamaDataPath}:/root/.ollama", $OllamaImage)

try {
    Write-Host "[INFO] Waiting for Ollama daemon..." -ForegroundColor Cyan
    $ready = $false
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        for ($i = 0; $i -lt 30; $i++) {
            docker exec $TempContainer ollama list *> $null
            if ($LASTEXITCODE -eq 0) {
                $ready = $true
                break
            }
            Start-Sleep -Seconds 2
        }
    }
    finally {
        $ErrorActionPreference = $prevPref
    }
    if (-not $ready) {
        throw "Temporary Ollama container did not become ready in time."
    }

    Write-Host "[4/4] Pulling models into .\data\ollama..." -ForegroundColor Green
    Write-Host "  - LLM: $LlmModel"
    Invoke-Docker @("exec", $TempContainer, "ollama", "pull", $LlmModel)

    Write-Host "  - Embedding: $EmbeddingModel"
    Invoke-Docker @("exec", $TempContainer, "ollama", "pull", $EmbeddingModel)
}
finally {
    Remove-ContainerIfExists -Name $TempContainer
}

Write-Host ""
Write-Host "[DONE] Offline bundle is ready!" -ForegroundColor Green
Write-Host "Transfer this directory (including data\ollama and offline-bundle\ai-stack-images.tar)"
Write-Host "to the air-gapped server, then run: .\scripts\start-offline.ps1"
