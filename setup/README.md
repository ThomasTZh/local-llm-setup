# Replicate this setup

A working text and vision inference endpoint for the two Swift profiles on two
16 GB GPUs, a separate Strata recipe for Qwen4, and an optional private search
stack and image generator. Steps 0 to 4 are the llama.cpp core and take about an
hour of wall time, most of it build and download. Steps 5 to 7 are independent
additions; Qwen4 on Strata is built separately as described in
[`strata/README.md`](strata/README.md).

Every path below assumes the recipe lives in `$AI_HOME`, default
`~/local-llm-setup`. Set `AI_HOME` to somewhere else and export it; every script
reads it.

```bash
export AI_HOME="$HOME/local-llm-setup"
```

## What you need

| Item | Minimum | Recorded machine |
|---|---|---|
| GPU | Two NVIDIA cards, 30 GB combined, compute 8.9 and 12.0 | RTX 4080 16 GB + RTX 5060 Ti 16 GB |
| Driver | A driver new enough for both cards | 620.70.06, open module |
| CUDA toolkit | 13.x with `nvcc` | 13.2 |
| Memory | 32 GB | 31 GiB |
| Disk | 110 GB for text, 150 GB with image generation | |
| Tools | `cmake`, `g++`, `git`, `python3`, `curl`, `hf` CLI | |

The catalogue is sized for 30 GB of VRAM. One 24 GB card would run the 15.2 GiB
Swift text model at a shorter context; one 16 GB card would not. The Qwen4 Q6_K
model is the tightest: its 30.6 GB of weights plus the 21.76 GB Q8 engram table
leave about 1.15 GiB free on the display card and 1.17 GiB on the second at
131,072 tokens.

## Step 0: check the machine

```bash
bash setup/preflight.sh
```

Prints one line per requirement and exits non-zero if something is missing. It
does not change anything.

## Step 1: build the engine

```bash
bash setup/build-llama.sh
```

Clones llama.cpp, checks out the pinned commit, which carries `qwen4` support, and
builds with CUDA and Flash Attention for both architectures. Expect the build to be
the longest single step; it is CPU-bound and uses all cores. The result is
`$AI_HOME/build/bin/llama-server` plus shared libraries in the same directory.

## Step 2: fetch the models

```bash
bash setup/download-models.sh
```

About 73 GB: the Swift 1.5 Qwen3.8-27B Q4_K_S weights, its F16 projector, the
QUASAR Q6_K main shard, the official Q8 engram table, the Unsloth MTP head and the
Qwen4 F16 projector. Ends by verifying all six SHA-256 values, so a truncated or
corrupted download fails here rather than at load time.

## Step 3: render the router config and start it

```bash
bash setup/router/install-router.sh
bash setup/router/start-router.sh
```

`install-router.sh` writes `$AI_HOME/runtime/models.ini` from the template,
substituting your `AI_HOME` for the placeholder paths, and fails if any model
file it references is missing. `start-router.sh` runs:

```bash
CUDA_DEVICE_ORDER=PCI_BUS_ID GGML_CUDA_DISABLE_GRAPHS=1 LLAMA_CACHE=... \
  llama-server --models-preset runtime/models.ini --models-max 1 \
               --host 127.0.0.1 --port 8080
```

Nothing is loaded yet. In another terminal:

```bash
curl -s http://127.0.0.1:8080/v1/models | python3 -m json.tool | grep '"id"'
```

Expect two ids and no process holding VRAM. The first request loads a model and
takes roughly half a minute; switching models unloads the previous one.

These two are the llama.cpp catalogue. Qwen4 Q6_K is not in it: it runs on Strata
at `127.0.0.1:8090`, built separately and documented in
[`strata/README.md`](strata/README.md). llama.cpp was measured with the older Q4
weights and rejected above 262,144 tokens, where the display card runs out of its
reserve.

To run it as a user service:

```bash
mkdir -p ~/.config/systemd/user
install -m 644 setup/router/local-ai-router.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now local-ai-router.service
loginctl enable-linger "$USER"     # keep it running after logout
```

The unit assumes `~/local-llm-setup`; edit the two paths if you installed
elsewhere.

For a desktop menu entry that starts the same script and stops it with Ctrl+C,
see [`../launchers/README.md`](../launchers/README.md).

## Step 4: verify

```bash
bash setup/verify.sh          # endpoints, catalogue, hashes
bash setup/verify.sh --load   # also generates a short reply
```

The `--load` run is the one that proves the GPUs actually work: it triggers a
model load and asks for a few tokens. It uses the Swift text id.

`verify.sh` checks the router, the Strata endpoint, the weight hashes, the search
stack, and the readiness gate. It reports a failure for each expected service
that is not running, so start Strata and the optional web stack before expecting
a full pass.

## Step 5: private search and crawl (optional)

```bash
bash setup/web-stack/install-web-stack.sh
```

Needs rootless Podman. Generates a SearXNG secret and a Crawl4AI API token,
pulls both images, installs two user services, and waits until both answer. It
prints the API token at the end.

Both units run `wait-for-network` before `podman run`. The helper waits up to 120
seconds for a host default route and working DNS, because user-scope
`network-online.target` does not wait for connectivity and the rootless network
stack copies host routing when the container starts. With no network at boot the
units fail and systemd retries them, so the stack comes up when connectivity
returns. Changing the host network while the containers run still needs
`systemctl --user restart local-ai-searxng local-ai-crawl4ai`. The
[boot readiness record](../verification/web-stack-boot-readiness.md) lists what
was checked and what was not.

Images are pinned by tag here, not by digest. The recorded machine pins digests;
if you want the same immutability, run `podman images --digests` after the first
pull and replace the tags in the two unit files with `@sha256:...` references.

## Step 6: image generation (optional)

See [`image-gen/README.md`](image-gen/README.md). Separate ComfyUI installation,
separate GPU, about 40 GB of weights. Not needed for text inference.

## Step 7: clients

See [`clients/README.md`](clients/README.md). The short version: point any
OpenAI-compatible client at `http://127.0.0.1:8080/v1` and use the model ids from
`GET /v1/models`.

## Adapting to different hardware

The numbers in the server config encode this machine's two cards. Change them,
not the architecture:

- `tensor-split` in `models.ini` is the share of layers per GPU. 28:36 gives the
  4080 slightly more, matching its slightly faster memory. Scale the pair to your
  VRAM ratio; the split does not have to sum to a fixed number.
- `--device CUDA0,CUDA1` plus `CUDA_DEVICE_ORDER=PCI_BUS_ID` fixes which card is
  CUDA0. Confirm with
  `nvidia-smi --query-gpu=index,uuid,pci.bus_id,name --format=csv`. If your
  faster card is not on the lower bus number, set `AI_GPU_UUIDS` to the two UUIDs
  in the order you want.
- `ctx-size` is the context that fits. With less VRAM, lower it. `cache-type-k`
  q8_0 and `cache-type-v` q5_1 are the compression that makes 217,088 tokens fit
  on 30 GB; dropping to q8_0/q8_0 costs VRAM, and raising toward f16 costs a lot.
- `threads` 7 and `threads-batch` 8 suit 10 cores with hyperthreading. Keep
  generation threads at or below physical core count.
- `mmproj-device = CUDA1` keeps the vision projector on the second card, which is
  where it fits alongside its share of the weights.
- `ubatch-size = 256` is a memory choice, not a speed choice: compute buffers
  grow with context times micro-batch.

## What was tested, and what was not

Executed on the recorded machine: this exact llama.cpp commit and build flags, the
router started from the published preset, both Swift models listed and served end
to end, hash verification of every download, the search and crawl services, and
the readiness gate before both web-stack services including a boot after the
change. Qwen4 was run on Strata at 131,072 tokens, with an image turn; see
[`../verification/qwen4-q6k-128k.md`](../verification/qwen4-q6k-128k.md).

Executed as part of preparing this recipe: the router preset was started from a
plain command line with no local tooling, and returned two model ids; every
script passes a shell syntax check; the ini rendering was run; the readiness
helper was exercised on a live network and with a failing probe, and both unit
files pass `systemd-analyze verify`.

Not executed: a full clean-machine run of these scripts, the Podman install path
(no container runtime in the environment used to write this), and the ComfyUI
installation. Answer quality at depth was not measured beyond the checks in the
verification records, so retrieval accuracy beyond the tested depth is unknown.
Steps that could not be run here are marked in the verification records at
[`../verification/catalogue-and-hashes.md`](../verification/catalogue-and-hashes.md)
and
[`../verification/web-stack-boot-readiness.md`](../verification/web-stack-boot-readiness.md).
