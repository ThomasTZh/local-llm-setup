# Serving Qwen4-35B-A3B QUASAR Q6_K with Strata

This is the second engine in this repository. The llama.cpp router in
[`../router/`](../router/) serves the Swift profiles; Strata serves Qwen4 at
131,072 tokens. Both engines coexist on different ports and never run at once.

The Q4 weights this recipe used previously are retired. The model is now the
QUASAR QAT Q6_K conversion, with the official Q8 engram table on NVMe and the
7 December Unsloth MTP head.

Everything below was run on the recorded machine. Where a documented step did not
work here, the workaround is written next to it instead of being left out.

## What you need

- The fork: <https://github.com/alesha-pro/Strata>, branch `qwen4-opt`, commit
  `a8f45982ba0c63d767e16536334919e94bac1e0b`.
- CUDA 13.2 and a host compiler the toolkit accepts. CUDA 13.2 refuses GCC 16, so
  the build here used `gcc-15`/`g++-15`.
- Python 3.10+ with the fork's `terminal/requirements.txt` in a virtualenv.
- About 85 GB of disk for the weights, the trunk copy, the pack, the MTP runtime
  and the build.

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
model". Its constants match this checkpoint (hidden 2048, 40 layers, 16 Q / 2 KV
heads, 256 experts top-8, expert ff 512, hyper-connection rank 256, one MTP layer),
and the engine prints the geometry name at start, so check that line after building.

## Prepare the weights

`setup/download-models.sh` fetches six files: the Swift pair, the Q6_K main shard,
the official Q8 engram table, the Unsloth MTP head and the F16 projector. Then
build the artefacts Strata needs:

```bash
T=terminal/tools
# 1. a 40-block trunk view: blk.40 (MTP) and the engram table are cut out
.venv/bin/python $T/qwen4_split_gguf.py \
  --gguf models/qwen4/Qwen4-35B-A3B-QUASAR-Q6_K-00001-of-00002.gguf \
  --out  models/strata/Qwen4-Q6_K-trunk40.gguf

# 2. the expert pack, built from the trunk, not from the published shard
.venv/bin/python $T/iq_pack.py \
  --gguf models/strata/Qwen4-Q6_K-trunk40.gguf \
  --out  models/strata/pack-q6km --compat-bf16

# 3. the expert profile
.venv/bin/python $T/make_profile.py --no-base --n-expert 256 --n-layer 40 \
  --out models/strata/expert-profile-40x256.bin

# 4. the MTP runtime from the Unsloth head
.venv/bin/python $T/qwen4_mtp_rt.py \
  --gguf models/qwen4/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf \
  --out models/strata/mtp-rt-new --experts q4_0
```

Two of those tools need patches to run; both are in [`../../patches/`](../../patches/)
and are applied by hand before steps 2 and 3:

- `iq_pack-rec-none.patch` fixes two crashes on conversion records that carry no
  method (`'NoneType' object is not a mapping`, then `KeyError: 'exact'`).
- `make_profile-n-layer.patch` adds `--n-layer`, because the tool hardcodes the
  48 layers of the other model family and the engine rejects a 48x256 profile for a
  40x256 model.

The Q6 pack does not re-quantize its expert bytes: `--compat-bf16` reported zero
rounded tensors on this file. Building the pack from the published shard instead
of the trunk would index `blk.40` tensors the trunk does not have.

## Run

The server is Python; it keeps the engine resident and speaks the OpenAI and
Anthropic APIs. The configuration used on the recorded machine is shown below;
save it as `qwen4-q6km-128k.json` and replace `<repo>` with the path to the
cloned Strata tree:

```json
{
  "exe": "<repo>/strata/build/strata",
  "args": ["--pack", "models/strata/pack-q6km",
           "--native", "models/strata/Qwen4-Q6_K-trunk40.gguf",
           "--native-dense-gguf", "models/strata/Qwen4-Q6_K-trunk40.gguf",
           "--ple-gguf", "models/ultra/Qwen4-35B-A3B-PLE-Q8_0.gguf",
           "--ple-io", "direct",
           "--expert-profile", "models/strata/expert-profile-40x256.bin",
           "--expert-cache", "auto", "--prefill", "auto",
           "--spec", "4", "--spec-min-p", "0.35",
           "--mtp", "models/strata/mtp-rt-new", "--mtp-hnorm", "stream", "--mtp-q4", "all",
           "--max-context", "131072", "--kv", "int8", "--vram-reserve-mib", "1024",
           "--vision", "--serve", "--layer-split", "22", "--gpu", "0,1"],
  "tokenizer": "models/strata/pack-q6km/tokenizer",
  "model_name": "qwen4-35b-a3b-q6k",
  "aliases": ["qwen4-35b-a3b-iq4-xs"],
  "host": "127.0.0.1", "port": 8090,
  "vision": {"exe": "<repo>/strata/build-vision/bin/strata-vision",
             "mmproj": "models/mmproj-Qwen4-35B-A3B-F16.gguf",
             "model": "models/strata/Qwen4-Q6_K-trunk40.gguf",
             "max_tokens": 300}
}
```

Then, from `strata/terminal`:

```bash
../.venv/bin/python -m serve.server --engine strata --config <path>/qwen4-q6km-128k.json \
  --port 8090 --host 127.0.0.1 --no-api-key
```

`--no-api-key` is safe only because the server binds loopback. The server starts
lazily; the first request loads the model. The old `iq4-xs` id is an alias kept for
sessions started before the rename; the primary id is `qwen4-35b-a3b-q6k`.

## Measured here

| Item | Value |
|---|---|
| Context | 131,072 tokens, int8 KV, one slot |
| Prefill at 128K | 4,095 tok/s (126,350-token prompt) |
| Decode at 128K | 59.6 tok/s |
| VRAM after the 128K request | 1,149 MiB free (4080) / 1,174 MiB (5060 Ti) |
| Layer split | K=22: 4080 layers 0-21, 5060 Ti layers 22-39 plus head and main stage |
| Engine writes | 0.0 MiB during the request |
| Quality suite | 24/24 valid runs on both Q6 and the Q4 control; saturated |
| External quality | QUASAR Q6_K 0.0183 KLD / 96.36% top-1 against Q4_K_M 93.20% |
| Vision | CPU encoder, image turn verified |

The automatic layer split chose K=31 (4080 31 layers, 5060 Ti 9) at 3,347 tok/s
prefill and 49.5 tok/s decode. K=22 moved nine layers to the second card and was
both fuller and faster.

Details and the quality record:
[`../../verification/qwen4-q6k-128k.md`](../../verification/qwen4-q6k-128k.md).

## Limits

- The expert cache is not persisted; every start re-learns which experts are hot.
- The Q8 engram table (21.76 GB) stays on NVMe and is read directly; it is not
  held in RAM.
- The engine pin is a single maintainer's fork with no releases. There is no second
  engine for this model: llama.cpp was measured with the older Q4 weights and
  rejected above 262,144 tokens, where the display card runs out of reserve.
- The Q4 weights and the 458,752-token deployment are retired; they are not fetched
  or built here.
