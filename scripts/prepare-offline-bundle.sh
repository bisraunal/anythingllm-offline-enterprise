#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Prepare Offline Bundle (Run on an INTERNET-CONNECTED machine)
# Pulls Docker images, downloads selected Ollama models into ./data/ollama,
# and exports Docker images to ./offline-bundle/ai-stack-images.tar.
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -f ".env" ]]; then
  echo "[INFO] .env not found, copying from .env.example..."
  cp .env.example .env
fi

# Load .env variables safely
set -a
# shellcheck disable=SC1091
source .env
set +a

OLLAMA_IMAGE="${OLLAMA_IMAGE:-ollama/ollama:latest}"
ANYTHINGLLM_IMAGE="${ANYTHINGLLM_IMAGE:-mintplexlabs/anythingllm:latest}"
LLM_MODEL="${OLLAMA_MODEL_PREF:-qwen2.5:7b}"
EMBEDDING_MODEL="${EMBEDDING_MODEL_PREF:-nomic-embed-text}"

mkdir -p offline-bundle data/ollama data/anythingllm/storage data/anythingllm/hotdir data/anythingllm/outputs

echo "[1/4] Pulling Docker images..."
docker pull "$OLLAMA_IMAGE"
docker pull "$ANYTHINGLLM_IMAGE"

echo "[2/4] Saving Docker images to offline-bundle/ai-stack-images.tar..."
docker save -o offline-bundle/ai-stack-images.tar "$OLLAMA_IMAGE" "$ANYTHINGLLM_IMAGE"

echo "[3/4] Starting temporary Ollama container to download models..."
TEMP_CONTAINER="enterprise-ollama-prep"
docker rm -f "$TEMP_CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$TEMP_CONTAINER" \
  -v "$ROOT_DIR/data/ollama:/root/.ollama" \
  "$OLLAMA_IMAGE" >/dev/null

cleanup() {
  docker rm -f "$TEMP_CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "[INFO] Waiting for Ollama daemon..."
for _ in $(seq 1 30); do
  if docker exec "$TEMP_CONTAINER" ollama list >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "[4/4] Pulling models into ./data/ollama..."
echo "  - LLM: $LLM_MODEL"
docker exec "$TEMP_CONTAINER" ollama pull "$LLM_MODEL"

echo "  - Embedding: $EMBEDDING_MODEL"
docker exec "$TEMP_CONTAINER" ollama pull "$EMBEDDING_MODEL"

echo ""
echo "[DONE] Offline bundle is ready!"
echo "Copy the entire project folder (including data/ollama and offline-bundle/ai-stack-images.tar)"
echo "to the air-gapped server, then run: ./scripts/start-offline.sh"
