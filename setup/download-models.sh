#!/usr/bin/env bash
# Fetch the six pinned model files and the Gemma chat template, then verify every
# hash. About 52 GB of downloads.
set -euo pipefail

AI_HOME="${AI_HOME:-$HOME/local-llm-setup}"
MODELS="$AI_HOME/models"
CONFIG="$AI_HOME/config"

SWIFT_REPO="ukisai/Swift-1.5-Qwen3.8-27B-GGUF"
SWIFT_REV="a1614465cfa35d04d3e8575d713fa779662b5eab"
GEMMA_REPO="llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF"
GEMMA_REV="053a14eaa2fb22e77f139d1adc5cb31960348765"
TEMPLATE_REPO="google/gemma-4-31B-it"
TEMPLATE_REV="842da3794eaa0b77d5f08bae87a17459d91ff475"
QWEN4_REPO="unsloth/Qwen4-35B-A3B-GGUF"
QWEN4_REV="85a51187d937d87d799be9a10fa30732ee31432c"

if ! command -v hf >/dev/null; then
  echo "the hf CLI is missing: pipx install huggingface_hub" >&2
  exit 1
fi

mkdir -p "$MODELS" "$CONFIG"

# Gated repositories need a token: hf auth login
hf download "$SWIFT_REPO" --revision "$SWIFT_REV" \
  --include "Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf" "mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf" \
  --local-dir "$MODELS"

hf download "$GEMMA_REPO" --revision "$GEMMA_REV" \
  --include "*Q4_0.gguf" \
  --local-dir "$MODELS"

# Qwen4 ships as two shards under a subdirectory; both stay under models/qwen4/
# so the split naming survives, and the projector is renamed to the preset's name.
# Both quants: UD-Q4_K_M is the primary (736K context), UD-IQ4_XS is the llama.cpp
# standby (128K). The second shard is the engram table and is byte-identical in the
# two quants in this repository, so it is downloaded once.
hf download "$QWEN4_REPO" --revision "$QWEN4_REV" \
  --include "UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf" \
            "UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf" \
            "UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf" \
            "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf" "mmproj-F16.gguf" \
  --local-dir "$MODELS"
mv -f "$MODELS/mmproj-F16.gguf" "$MODELS/mmproj-Qwen4-35B-A3B-F16.gguf"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
hf download "$TEMPLATE_REPO" --revision "$TEMPLATE_REV" \
  --include "chat_template.jinja" \
  --local-dir "$tmp"
install -m 644 "$tmp/chat_template.jinja" "$CONFIG/gemma4-chat-template.jinja"

cat > "$MODELS/SHA256SUMS" <<'SUMS'
46a360c2cdde61b044c0ec188aaca9127689ab0e2418e870de6127e47345ac2c  Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf
daa1116c9422fa390cc8688495da0e91781f92841dfc3b31a378ff252571745a  mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf
b51c17e9011abaf08158f9534be1b21f0cde4999a4a064c8d5286f4e2b2c37fa  gemma-4-31B-it-qat-q4_0-uncensored-heretic-Q4_0.gguf
513d029c8c267ee07c9d6742dd9958629bb73d4046604524ce3a6734b813120c  qwen4/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf
419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4  qwen4/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf
e726deb276e49404c7f4c9f9b095755f658504fc7a2debd81c23f50be45f7d76  qwen4/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf
397b01d27efe1fc0f3f53bafb33f9d4f065cb1c22d7e4b5d042823e03b571f89  qwen4/mtp-Qwen4-35B-A3B-Q8_0.gguf
3805de49141d2695d7d399ec67766b9f9d9b5f7b00050c1f3e78b3793be77ac6  mmproj-Qwen4-35B-A3B-F16.gguf
SUMS

echo
echo "verifying weights (about 52 GB of reads)"
( cd "$MODELS" && sha256sum -c SHA256SUMS )

echo "verifying the chat template"
echo "ae53464bf3be25802b3a5b37def7fd89667067d7577049b3b2d74c4d8de4c6d4  $CONFIG/gemma4-chat-template.jinja" | sha256sum -c -

echo
echo "all files verified"
echo "next: setup/router/install-router.sh, then setup/router/start-router.sh"
