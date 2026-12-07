#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Start Offline Stack (Run on an AIR-GAPPED / OFFLINE server)
# Loads Docker images from ./offline-bundle/ai-stack-images.tar if present,
# ensures a secure JWT_SECRET in .env, and starts services without internet.
# Usage:
#   ./scripts/start-offline.sh [--gpu]
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

USE_GPU=false
if [[ "${1:-}" == "--gpu" ]]; then
  USE_GPU=true
fi

mkdir -p data/ollama data/anythingllm/storage data/anythingllm/hotdir data/anythingllm/outputs

if [[ ! -f ".env" ]]; then
  echo "[INFO] Creating .env from .env.example..."
  cp .env.example .env
fi

# Replace default placeholder JWT_SECRET automatically for security
if grep -q "CHANGE_ME_TO_A_SECURE_RANDOM_STRING" .env; then
  if command -v openssl >/dev/null 2>&1; then
    RANDOM_SECRET="$(openssl rand -hex 32)"
  else
    RANDOM_SECRET="$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48)"
  fi
  sed -i.bak "s|CHANGE_ME_TO_A_SECURE_RANDOM_STRING_AT_LEAST_32_CHARS|${RANDOM_SECRET}|g" .env
  rm -f .env.bak
  echo "[INFO] Generated a new random JWT_SECRET in .env."
fi

TAR_PATH="offline-bundle/ai-stack-images.tar"
if [[ -f "$TAR_PATH" ]]; then
  echo "[1/2] Loading offline Docker images from $TAR_PATH..."
  docker load -i "$TAR_PATH"
else
  echo "[INFO] $TAR_PATH not found; assuming Docker images are already loaded locally."
fi

echo "[2/2] Starting AnythingLLM + Ollama stack..."
if [[ "$USE_GPU" == "true" ]]; then
  docker compose -f docker-compose.yml -f docker-compose.gpu.yml up -d --pull never
else
  docker compose -f docker-compose.yml up -d --pull never
fi

echo ""
echo "[DONE] Stack is running offline."
echo "UI URL: http://localhost:$(grep -E '^ANYTHINGLLM_PORT=' .env | cut -d '=' -f2 || echo 3001)"
echo "Check loaded models with: docker exec enterprise-ollama ollama list"
