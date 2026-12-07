#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Pull Configured Models into Running Ollama Container (Online Setup / Updates)
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ -f ".env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

LLM_MODEL="${OLLAMA_MODEL_PREF:-qwen2.5:7b}"
EMBEDDING_MODEL="${EMBEDDING_MODEL_PREF:-nomic-embed-text}"

echo "[INFO] Pulling LLM model: $LLM_MODEL"
docker compose exec ollama ollama pull "$LLM_MODEL"

echo "[INFO] Pulling Embedding model: $EMBEDDING_MODEL"
docker compose exec ollama ollama pull "$EMBEDDING_MODEL"

echo "[DONE] Installed models:"
docker compose exec ollama ollama list
