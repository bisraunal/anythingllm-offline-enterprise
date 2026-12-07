# ==============================================================================
# Pull Configured Models into Running Ollama Container (Online Setup / Updates)
# ==============================================================================

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")

$RootDir = Split-Path -Parent $PSScriptRoot
Set-Location $RootDir

Assert-DockerRunning

$envMap = Read-DotEnv ".env"
$LlmModel = if ($envMap["OLLAMA_MODEL_PREF"]) { $envMap["OLLAMA_MODEL_PREF"] } else { "qwen2.5:7b" }
$EmbeddingModel = if ($envMap["EMBEDDING_MODEL_PREF"]) { $envMap["EMBEDDING_MODEL_PREF"] } else { "nomic-embed-text" }

Write-Host "[INFO] Pulling LLM model: $LlmModel" -ForegroundColor Green
Invoke-Docker @("compose", "exec", "ollama", "ollama", "pull", $LlmModel)

Write-Host "[INFO] Pulling Embedding model: $EmbeddingModel" -ForegroundColor Green
Invoke-Docker @("compose", "exec", "ollama", "ollama", "pull", $EmbeddingModel)

Write-Host "[DONE] Installed models:" -ForegroundColor Green
Invoke-Docker @("compose", "exec", "ollama", "ollama", "list")
