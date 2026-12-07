# Shared PowerShell helpers for AnythingLLM + Ollama scripts.

function Read-DotEnv {
    param([string]$Path = ".env")
    $map = @{}
    if (-not (Test-Path $Path)) {
        return $map
    }
    Get-Content $Path | ForEach-Object {
        if ($_ -match '^\s*([^#][^=]+?)\s*=\s*(.*)\s*$') {
            $map[$matches[1].Trim()] = $matches[2].Trim()
        }
    }
    return $map
}

function Assert-DockerRunning {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw "Docker CLI not found. Please install Docker Desktop and ensure 'docker' is in PATH."
    }

    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        docker info *> $null
        if ($LASTEXITCODE -ne 0) {
            throw "Docker daemon is not running (cannot connect to Docker Desktop Linux Engine). Please start Docker Desktop, wait until it says 'Engine running', and try again."
        }
    }
    finally {
        $ErrorActionPreference = $prevPref
    }
}

function Invoke-Docker {
    param([Parameter(Mandatory = $true)][string[]]$ArgsList)
    & docker @ArgsList
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed (exit code $LASTEXITCODE): docker $($ArgsList -join ' ')"
    }
}

function Remove-ContainerIfExists {
    param([Parameter(Mandatory = $true)][string]$Name)
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $existing = docker ps -a --filter "name=^/${Name}$" --format "{{.Names}}" 2>$null
        if ($existing) {
            docker rm -f $Name *> $null
        }
    }
    finally {
        $ErrorActionPreference = $prevPref
    }
}
