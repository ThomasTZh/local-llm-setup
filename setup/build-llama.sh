#!/usr/bin/env bash
# Build llama.cpp at the pinned commit with the flags this catalogue was built with.
set -euo pipefail

AI_HOME="${AI_HOME:-$HOME/local-llm-setup}"
LLAMA_REPO="https://github.com/ggml-org/llama.cpp"
# The commit that carries the Inkling-2 arch and the loop-pass fix (PR #32704).
LLAMA_COMMIT="8d60873dfb8619f2b5ed31adfbab07cccb40db5c"
# Local patch from upstream PR #32752: builds the relative-position attention
# mask in chunks. Without it the Inkling profile needs an 18 GiB compute buffer
# at 180,224 tokens and cannot load on 30 GB of VRAM.
MASK_PATCH_SHA256="9327ad4082c3a3b2c1800c12070448a1ab2dd3f0cf2bf1070635c5a96e833256"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MASK_PATCH="$here/../patches/inkling2-mask-chunks-32752.patch"
SRC="$AI_HOME/src/llama.cpp"
BUILD="$AI_HOME/build"
mkdir -p "$AI_HOME/src"

if [ ! -d "$SRC/.git" ]; then
  git clone "$LLAMA_REPO" "$SRC"
fi
git -C "$SRC" fetch --tags
git -C "$SRC" checkout --detach "$LLAMA_COMMIT"
git -C "$SRC" submodule update --init --recursive

echo "checking the mask patch"
echo "$MASK_PATCH_SHA256  $MASK_PATCH" | sha256sum -c -
# Applying twice is a no-op, so a re-run of this script stays safe.
if git -C "$SRC" apply --check "$MASK_PATCH" 2>/dev/null; then
  git -C "$SRC" apply "$MASK_PATCH"
  echo "applied the mask-chunking patch on top of $LLAMA_COMMIT"
elif git -C "$SRC" apply --reverse --check "$MASK_PATCH" 2>/dev/null; then
  echo "mask-chunking patch already applied"
else
  echo "the mask patch does not apply to this tree; resolve it before building" >&2
  exit 1
fi

# 89 covers the RTX 4080; 120 covers the RTX 5060 Ti. Add 120a instead of 120 if
# you want the Blackwell feature-a target. Flash Attention is built in; add
# -DGGML_CUDA_FA_ALL_QUANTS=ON only if you need every quantised KV type.
cmake --fresh -S "$SRC" -B "$BUILD" \
  -DGGML_CUDA=ON \
  -DGGML_CUDA_FA=ON \
  -DCMAKE_CUDA_ARCHITECTURES="89;120" \
  -DCMAKE_CUDA_FLAGS=--cudart=shared \
  -DCMAKE_CUDA_RUNTIME_LIBRARY=Shared \
  -DBUILD_SHARED_LIBS=ON \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLAMA_CURL=OFF

cmake --build "$BUILD" --config Release -j "$(nproc)"

# Shared-lib build: the binary is a small stub, the code lives in build/bin/*.so
"$BUILD/bin/llama-server" --version
echo
echo "built at $BUILD/bin/llama-server"
echo "next: setup/download-models.sh, then setup/router/install-router.sh"
