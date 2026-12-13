#!/usr/bin/env bash
# Fetch the six pinned model files, then verify every hash. About 73 GB of
# downloads. The Q4 weights are retired; the Qwen4 main model is QUASAR Q6_K
# and the engram table is the official Q8 file.
set -euo pipefail

AI_HOME="${AI_HOME:-$HOME/local-llm-setup}"
MODELS="$AI_HOME/models"

SWIFT_REPO="ukisai/Swift-1.5-Qwen3.8-27B-GGUF"
SWIFT_REV="a1614465cfa35d04d3e8575d713fa779662b5eab"
UNSLOTH_REPO="unsloth/Qwen4-35B-A3B-GGUF"
UNSLOTH_REV="85a51187d937d87d799be9a10fa30732ee31432c"
QUASAR_REPO="QUASAR-QAT/Qwen4-35B-A3B-GGUF"
STRATA_REPO="strata-engine/Qwen4-35B-A3B-Strata"

if ! command -v hf >/dev/null; then
  echo "the hf CLI is missing: pipx install huggingface_hub" >&2
  exit 1
fi

mkdir -p "$MODELS/qwen4" "$MODELS/ultra"

# Swift text and vision profiles, unchanged.
hf download "$SWIFT_REPO" --revision "$SWIFT_REV" \
  --include "Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf" "mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf" \
  --local-dir "$MODELS"

# Qwen4 F16 projector from the pinned Unsloth revision.
hf download "$UNSLOTH_REPO" --revision "$UNSLOTH_REV" \
  --include "mmproj-F16.gguf" --local-dir "$MODELS"
mv -f "$MODELS/mmproj-F16.gguf" "$MODELS/mmproj-Qwen4-35B-A3B-F16.gguf"

# MTP head: the 7 December update lives on the repository's main branch.
hf download "$UNSLOTH_REPO" --revision main \
  --include "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf" --local-dir "$MODELS/qwen4"

# QUASAR QAT main shard. The second shard of this repository is its own PLE
# table and is not fetched; the official Q8 table below is used instead.
hf download "$QUASAR_REPO" --revision main \
  --include "Qwen4-35B-A3B-QUASAR-Q6_K-00001-of-00002.gguf" --local-dir "$MODELS/qwen4"

# Official Q8 engram table, read directly from NVMe.
hf download "$STRATA_REPO" --revision main \
  --include "Qwen4-35B-A3B-PLE-Q8_0.gguf" --local-dir "$MODELS/ultra"

cat > "$MODELS/SHA256SUMS" <<'SUMS'
46a360c2cdde61b044c0ec188aaca9127689ab0e2418e870de6127e47345ac2c  Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf
daa1116c9422fa390cc8688495da0e91781f92841dfc3b31a378ff252571745a  mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf
2f3ee12f698689d7e0c19a0292a0d03c29dbac47033e9c37b7afef570813314e  qwen4/Qwen4-35B-A3B-QUASAR-Q6_K-00001-of-00002.gguf
09ee7bbed8eb6e8108c4d5eadbfb34f24e899a74ebae65a6675e7b0d660d7cf6  qwen4/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf
d40e5a44c5859d1a9c215c219feb1108d212898f8f3b74565703e3147d7bbf56  ultra/Qwen4-35B-A3B-PLE-Q8_0.gguf
3805de49141d2695d7d399ec67766b9f9d9b5f7b00050c1f3e78b3793be77ac6  mmproj-Qwen4-35B-A3B-F16.gguf
SUMS

echo
echo "verifying weights (about 73 GB of reads)"
( cd "$MODELS" && sha256sum -c SHA256SUMS )

echo
echo "all files verified"
echo "next: build the Q6 trunk, pack and MTP runtime in setup/strata/README.md"
