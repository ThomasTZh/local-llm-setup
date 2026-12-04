# Serving Qwen4-35B-A3B with Strata

This is the second engine in this repository. The llama.cpp router in
[`../router/`](../router/) serves the other three profiles; Strata serves Qwen4 at
524,288 tokens because on this machine llama.cpp runs out of display-card reserve
above 262,144. Both engines coexist on different ports and never run at once.

Everything below was run on the recorded machine. Where a documented step did not
work here, the workaround is written next to it instead of being left out.

## What you need

- The fork: <https://github.com/alesha-pro/Strata>, branch `qwen4-opt`, commit
  `a8f45982ba0c63d767e16536334919e94bac1e0b`.
- CUDA 13.2 and a host compiler the toolkit accepts. CUDA 13.2 refuses GCC 16, so
  the build here used `gcc-15`/`g++-15`.
- Python 3.10+ with the fork's `terminal/requirements.txt` in a virtualenv.
- About 55 GB of disk for the weights, the trunk copy, the packs and the build.

## Build

The fork's quickstart omits three options that matter, so this is the command that
actually works:

```bash
git clone --branch qwen4-opt https://github.com/alesha-pro/Strata.git strata
cd strata
cmake -B build -S engine -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=/usr/bin/gcc-15 -DCMAKE_CXX_COMPILER=/usr/bin/g++-15 \
  -DCMAKE_CUDA_HOST_COMPILER=/usr/bin/g++-15 -DCMAKE_CUDA_COMPILER=/usr/bin/nvcc \
  -DCMAKE_CUDA_FLAGS=--cudart=shared -DCMAKE_CUDA_RUNTIME_LIBRARY=Shared \
  -DSTRATA_ENABLE_CUDA=ON -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_GEOMETRY=q4_lite -DCMAKE_CUDA_ARCHITECTURES="89;120"
cmake --build build -j
cmake -B build-vision -S terminal/tools/vision -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build-vision -j
python3 -m venv .venv && .venv/bin/pip install -r terminal/requirements.txt
```

Why each non-default option is there:

| Option | Default | Why it must be changed |
|---|---|---|
| `STRATA_ENABLE_CUDA` | `OFF` | Without it the build has no CUDA targets at all |
| `STRATA_GEOMETRY` | `flash_next` | Qwen4's shape is `q4_lite`; the default compiles another model's kernels |
| `CMAKE_CUDA_FLAGS=--cudart=shared` | static runtime | CMake's CUDA probe cannot link here because no static CUDA runtime is installed |
| `gcc-15` | system `g++` (16.2.1) | CUDA 13.2 rejects GCC later than 15 |

`q4_lite` is described in its own header as "a synthetic target, not a published
model". Its constants do match this checkpoint (hidden 2048, 40 layers, 16 Q / 2 KV
heads, 256 experts top-8, expert ff 512, hyper-connection rank 256, one MTP layer),
and the engine prints the geometry name at start, so check that line after building.

## Prepare the weights

Download the two UD-Q4_K_M shards, the MTP sidecar and the F16 projector as
`setup/download-models.sh` does. Then build the three artefacts Strata needs:

```bash
T=terminal/tools
# 1. a 40-block trunk view: blk.40 (MTP) and the engram table are cut out
.venv/bin/python $T/qwen4_split_gguf.py \
  --gguf models/qwen4/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf \
  --out  models/strata/Qwen4-35B-A3B-trunk40.gguf

# 2. the expert pack, built from the trunk, not from the published shard
.venv/bin/python $T/iq_pack.py \
  --gguf models/strata/Qwen4-35B-A3B-trunk40.gguf \
  --out  models/strata/pack-trunk40 --compat-bf16

# 3. the expert profile and the MTP runtime pack
.venv/bin/python $T/make_profile.py --no-base --n-expert 256 --n-layer 40 \
  --out models/strata/expert-profile-40x256.bin
.venv/bin/python $T/qwen4_mtp_rt.py \
  --gguf models/qwen4/mtp-Qwen4-35B-A3B-Q8_0.gguf \
  --out models/strata/mtp-rt --experts q4_0
```

Two of those tools needed patches to run; both are in [`../../patches/`](../../patches/)
and are applied by hand before step 2 and step 3:

- `iq_pack-rec-none.patch` fixes two crashes on conversion records that carry no
  method (`'NoneType' object is not a mapping`, then `KeyError: 'exact'`).
- `make_profile-n-layer.patch` adds `--n-layer`, because the tool hardcodes the
  48 layers of the other model family and the engine rejects a 48x256 profile for a
  40x256 model.

Building the pack from the published shard instead of the trunk produces a pack that
indexes `blk.40` tensors the trunk does not have, and the engine refuses to start.

## Run

The server is Python; it keeps the engine resident and speaks the OpenAI and
Anthropic APIs. The configuration lives in `strata.json`:

```json
{
  "exe": "<repo>/strata/build/strata",
  "args": ["--pack", "models/strata/pack-trunk40",
           "--native", "models/strata/Qwen4-35B-A3B-trunk40.gguf",
           "--native-dense-gguf", "models/strata/Qwen4-35B-A3B-trunk40.gguf",
           "--ple-gguf", "models/qwen4/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf",
           "--ple-io", "ram",
           "--expert-profile", "models/strata/expert-profile-40x256.bin",
           "--expert-cache", "auto", "--prefill", "auto",
           "--spec", "4", "--spec-min-p", "0.35",
           "--mtp", "models/strata/mtp-rt", "--mtp-hnorm", "stream", "--mtp-q4", "all",
           "--max-context", "458752", "--kv", "int8", "--vram-reserve-mib", "1024",
           "--vision", "--serve", "--layer-split", "auto"],
  "tokenizer": "models/strata/pack-trunk40/tokenizer",
  "model_name": "qwen4-35b-a3b-iq4-xs",
  "host": "127.0.0.1", "port": 8090,
  "env": {"CUDA_DEVICE_ORDER": "PCI_BUS_ID",
          "CUDA_VISIBLE_DEVICES": "<gpu-uuid-0>,<gpu-uuid-1>"},
  "vision": {"exe": "<repo>/strata/build-vision/bin/strata-vision",
             "mmproj": "models/mmproj-Qwen4-35B-A3B-F16.gguf",
             "model": "models/strata/Qwen4-35B-A3B-trunk40.gguf",
             "max_tokens": 300}
}
```

Then, from `strata/terminal`:

```bash
../.venv/bin/python -m serve.server --engine strata --config <path>/strata.json \
  --port 8090 --host 127.0.0.1 --no-api-key
```

`--no-api-key` is safe only because the server binds loopback. Expect 60-90 seconds
before `/health` reports `"loaded": true`; the engram table is read into RAM at start.

## Measured here

| Item | Value |
|---|---|
| VRAM at 458,752 | 1,097 MiB free (4080) / 3,524 MiB (5060 Ti) at rest |
| Prefill | about 4,140 tok/s; a 455,718-token prompt in about 2 minutes |
| Decode | 57-81 tok/s across runs at 458,752 |
| MTP acceptance | 24-31 of 35-47 drafts |
| Vision | CPU encoder, no VRAM, correct on a real screenshot |

Details and the ladder: [`../../verification/qwen4-context-ladder.md`](../../verification/qwen4-context-ladder.md).

## Limits

- The expert cache is not persisted; every start re-learns which experts are hot.
- The engram table (10.7 GiB) is resident in RAM only while the server runs.
- The engine pin is a single maintainer's fork with no releases. There is no second
  engine for this model: llama.cpp was measured as a fallback and rejected above
  262,144 tokens, where the display card runs out of reserve.
