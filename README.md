# Local LLM setup

This repository records how to run several AI tools on one desktop computer, with
no cloud service and no internet connection. It lists the exact programs, files,
and settings that worked together, so the same setup can be rebuilt on a similar
machine. Each claim is backed by a check, and steps that were never run are
marked as untested.

## Purpose and gaps

The repository exists so that a working local-AI deployment can be rebuilt from
a written record instead of from a running machine.

- **Gap:** upstream documentation covers each component in isolation [1][2][3].
  It does not pin the engine build, weight revisions, hashes, and container
  versions that worked together on two GPUs, and it does not separate claims
  that were checked from claims that were not.
- **Approach:** publish those pinned identifiers, a scripted recipe under
  [`setup/`](setup/README.md), and verification records that mark what was not
  run.

## Features

- **Text and vision inference:** a llama.cpp [1] router on `127.0.0.1:8080`
  holds two profiles and loads one at a time, and a second engine serves the long-context model.
- **Long context on 30 GB:** 217,088 tokens for text and 180,224 for vision on the
  router, and **131,072 tokens** for Qwen4-35B-A3B QUASAR Q6_K on a second engine,
  Strata, with an int8 cache. Qwen4 runs there only; llama.cpp was measured with the
  older Q4 weights and runs out of display-card reserve above 262,144 tokens.
- **A second model family, on a second engine:** Qwen4-35B-A3B QUASAR Q6_K
  [8][9][11][12] runs at 131,072 tokens on Strata [10]. The official Q8 engram
  table stays on NVMe. llama.cpp serves the other two profiles only.
  Measured limits and the comparison are in
  [`verification/qwen4-q6k-128k.md`](verification/qwen4-q6k-128k.md);
  the Strata recipe is under [`setup/strata/`](setup/strata/README.md).
- **Zero idle VRAM on the router:** nothing is preloaded; `GET /v1/models` lists
  two ids and a request loads only the model it names. Strata loads its model when
  it starts and is launched on demand.
- **Private search and crawl:** SearXNG [5] on `8888` and Crawl4AI [6] on
  `11235`, both in rootless Podman containers, exposed as three tools
  (`web_search`, `web_fetch`, `web_crawl`); service start waits for host network
  readiness so a cold boot cannot leave a container without egress.
- **On-demand images:** ComfyUI [4] with Sakura Qwen Image 2.1 Turbo [3] on the
  second card, started and stopped independently of inference.
- **Rebuild and check:** `setup/preflight.sh`, `build-llama.sh`,
  `download-models.sh`, `router/install-router.sh`, `router/start-router.sh`
  and `verify.sh`; steps 0 to 4 take about an hour, mostly build and download.
- **Menu entry for start and stop:** `bash launchers/install-launcher.sh` adds
  one application-menu entry that starts the same router and stops it cleanly
  with Ctrl+C. It opens no browser.

## Not for / limitations

- **Not for one 16 GB card.** The catalogue assumes roughly 30 GB across two
  cards; one 16 GB card cannot hold the default profile, and one 24 GB card
  would need a shorter context. The Q6_K profile on Strata is the tightest and
  sets that ceiling.
- **Two engines, one at a time.** Strata holds about 30.6 GB for as long as it runs,
  so it and the router cannot both serve models; the same applies to photo editing
  while it is loaded.
- **One Qwen4 engine, and it is a fork.** Strata is a single maintainer's branch with
  no releases; if it breaks, Qwen4 is unavailable until it is rebuilt. The engine
  choice and its measurements are recorded rather than assumed.
- **Not a multi-user service.** Every service binds to loopback except the
  second DSH preset on `3081`. One model is resident at a time, and a request
  that switches profiles waits for the load.
- **Speed numbers cover one model.** Prefill and decode were measured for Qwen4
  Q6_K on the fork; the other profiles have no measured speeds here. The eight-task
  quality suite was saturated, so it does not separate Q6 from the retired Q4.
- **Some checks could not run.** PCIe topology and peer-access tests need NVIDIA
  device nodes that the recording shell did not have. GPU memory in use was read
  from `nvidia-smi` for this release.
- **Not everything was executed.** A clean-machine run of the full sequence, the
  Podman install path, and starting ComfyUI were not run. The scripted recipe and
  its checks were run from a copy of this tree against the recorded build and
  weights, not from an empty machine. Details are in
  [`setup/README.md`](setup/README.md) and the verification records.
- **Weights and container images are not redistributed.** They are fetched from
  upstream under their own licences; see [Licenses](#licenses).
- **No orchestration or remote access.** This is a single-workstation setup, not
  a cluster or a hosted service.

## Reproduction environment

| Component | Requirement |
| --- | --- |
| Operating system | Nobara 44 (Fedora-based KDE), kernel 7.3.4, x86_64 |
| Language/compiler | `g++` and CMake for the llama.cpp build; CUDA toolkit 13.2 (`nvcc` V13.2.51); Python 3.13 for the image stack |
| Hardware | Intel i5-12600K, 10 cores and 16 threads, 31 GiB RAM; RTX 4080 16 GB (Ada, compute 8.9) and RTX 5060 Ti 16 GB (Blackwell, compute 12.0), no NVLink; NVIDIA 620.70.06 open kernel module |
| Libraries | llama.cpp `1.1.1-dev` build 12992 at commit `a274a3948`; Strata `qwen4-opt` `a8f45982` [10]; CUDA 13.2; PyTorch 2.13.0+cu130; ComfyUI 0.37.0; ComfyUI-GGUF `373048b` |
| Input | None. The recipe downloads about 73 GB of weights and verifies six SHA-256 values |

## Install and run

Run from the repository root. The recipe installs into `AI_HOME`, default
`~/local-llm-setup`.

```bash
export AI_HOME="$HOME/local-llm-setup"

# 0. check GPUs, toolkit, disk, and memory; changes nothing
bash setup/preflight.sh

# 1. clone llama.cpp at the pinned commit and compile it
bash setup/build-llama.sh

# 2. fetch about 73 GB of weights and verify six SHA-256 values
bash setup/download-models.sh

# 3. render the router preset and start it on 127.0.0.1:8080
bash setup/router/install-router.sh
bash setup/router/start-router.sh

# 4. verify endpoints, catalogue, and hashes; --load forces one generation
bash setup/verify.sh
bash setup/verify.sh --load
```

Optional additions:

```bash
bash setup/web-stack/install-web-stack.sh   # SearXNG and Crawl4AI
bash launchers/install-launcher.sh          # menu entry for the router
# image generation: see setup/image-gen/README.md
```

Expected output: `GET /v1/models` lists two ids with nothing loaded;
`verify.sh` reports the router, the Strata Q6 endpoint, the two router ids,
both web services when installed, and six matching weight hashes; `verify.sh --load` returns a short
reply. The launcher installs a menu entry that starts the same router and stops
it with Ctrl+C; see [`launchers/README.md`](launchers/README.md). Requirements,
per-card tuning, and the exact unexecuted steps are in
[`setup/README.md`](setup/README.md).

## Layout

| Component | Path | Contents | Class |
| --- | --- | --- | --- |
| Project description | `README.md` | This page | Original |
| Licence | `LICENSE` | MIT for the original files, listed inside | Original |
| Third-party record | `THIRD_PARTY.md` | Every upstream project, revision, licence, and what changed | Original |
| Rebuild recipe | `setup/` | Scripts, a network readiness helper, service units, router preset template, example environment files | Original |
| Double-click launcher | `launchers/` | Supervisor, installer, uninstaller, and usage note | Original |
| Launcher profiles | `config/profiles.json` | Context, cache, split, build pin, and patch settings; local paths and device identifiers removed | Original |
| Weight record | `models/manifest.json` | Repositories, revisions, byte counts, SHA-256 hashes | Original |
| Container record | `web-stack/images.json` | SearXNG and Crawl4AI versions and tags; digests omitted | Original |
| Image stack record | `image-gen/manifest.json` | ComfyUI revisions and asset hashes | Original |
| Verification records | `verification/` | What was checked, how, and what was not | Original |
| Tool patches | `patches/` | Two small fixes so the Strata conversion tools run, as diffs against the pinned fork | Modified third-party |
| Strata recipe | `setup/strata/` | Build flags that work, the three conversions, the server config, the measurements | Original |
| llama.cpp | — | Build 12992, commit `a274a3948`; MIT [1] | Third-party |
| Swift 1.5 Qwen3.8-27B | — | Revision `a1614465`, Q4_K_S weights plus F16 projector [2] | Third-party |
| Qwen4-35B-A3B QUASAR Q6_K | — | Main shard from QUASAR QAT [11], official Q8 engram table [12], Unsloth MTP head and projector [8], on the Qwen4 base [9] | Third-party |
| Strata and its `qwen4-opt` fork | — | Engine `a8f45982`; MIT [10] | Third-party |
| Sakura Qwen Image 2.1 Turbo | — | Revision `583e2bf9`, Qwen Research Licence [3] | Third-party |
| ComfyUI and ComfyUI-GGUF | — | 0.37.0 and `373048b`; GPL-3.0 and Apache-2.0 [4] | Third-party |
| SearXNG | — | 2026.9.25; AGPL-3.0 [5] | Third-party |
| Crawl4AI | — | 0.9.4; Apache-2.0 [6] | Third-party |

No upstream file is copied into this repository except the two patches, which
are reviewable diffs. The third-party rows are fetched during installation and keep
their own licences. Full attribution and reconstruction steps are in
[`THIRD_PARTY.md`](THIRD_PARTY.md).

## Results

| Check | Conditions | Result |
| --- | --- | --- |
| Weight integrity | Six weight files on disk against [`models/manifest.json`](models/manifest.json) | All match; prefixes `46a360c2…`, `daa1116c…`, `2f3ee12f…`, `09ee7bbe…`, `d40e5a44…`, `3805de49…` |
| Engine build | Pinned commit `a274a3948`, no patch applied, CUDA 13.2, arches 8.9 and 12.0 | `b12992-a274a3948` reports from the running server; the recipe builds the same commit |
| Router preset | Rendered by `install-router.sh` into a scratch `AI_HOME` | `models.ini` written, all referenced files present, three sections |
| Model catalogue | Release-tree router on an alternate port | Two ids, all unloaded |
| Recipe checks | `setup/verify.sh --load` against that router | Pass: router role, two ids, six weight hashes, both web services, readiness gate, one generation. The first run failed the generation step because a 16-token budget was consumed by reasoning; the budget is now 64 |
| Other profiles on the new engine | One short turn each, plus an image turn for the vision profile | All answered; thinking separated from content |
| Qwen4 Q6_K at 128K | One fresh 126,350-token prompt, 256 output tokens, K=22 split | 4,095 tok/s prefill, 59.6 tok/s decode, 32.1 s wall; 1,149 MiB free on the 4080 and 1,174 MiB on the 5060 Ti; 0.0 MiB engine writes |
| Qwen4 split comparison | Automatic K=31 versus manual K=22 at 128K | Auto: 3,347 tok/s prefill, 49.5 tok/s decode, 1,055 / 4,724 MiB free. K=22: 4,095 / 59.6, 1,149 / 1,174 MiB free |
| Qwen4 quality suite | Eight tasks, three repeats, DSH headless | 24/24 valid runs on both Q6 and the retired Q4 control; saturated. External QUASAR protocol: 96.36% top-1 for Q6 against 93.20% for Q4 |
| Qwen4 vision | CPU encoder | Test image described correctly; 0 VRAM for the encoder |
| Upstream links | One request per model repository | All resolve at the recorded revisions |

Not run: a clean-machine execution of the recipe, the Podman install path,
starting ComfyUI, and multi-hour sessions. The quality suite was run; see
`verification/qwen4-q6k-128k.md`.

Evidence for the catalogue, weight-integrity and preset rows is in
[`verification/catalogue-and-hashes.md`](verification/catalogue-and-hashes.md).

## Acknowledgements

- The llama.cpp [1] authors for the engine, and the model publishers
  [2][8][9][11][12] for weights.
- Qwen published Qwen4-35B-A3B; QUASAR QAT published the Q6_K conversion, the
  official Strata repository supplies the Q8 engram table, and Unsloth supplies
  the MTP head and projector [8][9][11][12]; Strata and its fork provide the
  second engine [10].
- Sakura Qwen Image 2.1 Turbo [3] builds on Qwen-Image-2.1-Turbo [7]; both are
  used under the Qwen Research Licence.
- The ComfyUI and ComfyUI-GGUF maintainers [4], SearXNG [5], and Crawl4AI [6]
  provide the runtimes behind the optional stacks.
- DSH and Pi act as clients in the recorded deployment; neither is distributed
  here.

## References

1. ggml-org. *llama.cpp*, commit `a274a3948fa5c917d54a3f28fe8af74bca513688`, MIT Licence. <https://github.com/ggml-org/llama.cpp/commit/a274a3948fa5c917d54a3f28fe8af74bca513688>
2. ukisai. *Swift-1.5-Qwen3.8-27B-GGUF*, revision `a1614465cfa35d04d3e8575d713fa779662b5eab`; licence as stated on the model card. <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF/tree/a1614465cfa35d04d3e8575d713fa779662b5eab>
3. webmp3. *Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF*, revision `583e2bf97f2df7b6e194df07a2f4d8185d7989c1`, Qwen Research Licence. <https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF>
4. Comfy-Org. *ComfyUI* 0.37.0, commit `73c9bad4d21e7addbe1d13bc92eee0f1431b017d`, GPL-3.0. <https://github.com/Comfy-Org/ComfyUI/releases/tag/v0.37.0>; leejet. *ComfyUI-GGUF*, commit `373048b8403a7820620065210a691263d4da0a61`, Apache-2.0. <https://github.com/leejet/ComfyUI-GGUF/commit/373048b8403a7820620065210a691263d4da0a61>
5. SearXNG. *SearXNG* 2026.9.25, AGPL-3.0; container `ghcr.io/searxng/searxng`. <https://github.com/searxng/searxng/pkgs/container/searxng>
6. UncleCode. *Crawl4AI* 0.9.4, Apache-2.0; image `docker.io/unclecode/crawl4ai`. <https://hub.docker.com/r/unclecode/crawl4ai/tags?name=0.9.4>
7. Qwen. *Qwen-Image-2.1-Turbo*, base model for [3]. <https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo>
8. Unsloth. *Qwen4-35B-A3B-GGUF*, projector at revision `85a51187d937d87d799be9a10fa30732ee31432c`; the 7 December MTP head on `main`; Apache-2.0. <https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF>
9. Qwen. *Qwen4-35B-A3B*, Apache-2.0. <https://huggingface.co/Qwen/Qwen4-35B-A3B>
10. Niko1221. *Strata*, MIT, <https://github.com/Niko1221/Strata>; the `qwen4-opt` fork at <https://github.com/alesha-pro/Strata>, commit `a8f45982ba0c63d767e16536334919e94bac1e0b`.

## Licenses

- **Original files:** MIT, see [`LICENSE`](LICENSE), which lists every path it
  covers. This repository grants no rights over third-party material.
- **The patches:** the two files under `patches/` change Strata's Python tools,
  which are MIT licensed; they are attributed in [`THIRD_PARTY.md`](THIRD_PARTY.md).
- **Third-party components:** not redistributed here. Each keeps its upstream
  licence: llama.cpp MIT [1], ComfyUI GPL-3.0 [4], ComfyUI-GGUF Apache-2.0 [4],
  SearXNG AGPL-3.0 [5], Crawl4AI Apache-2.0 [6], and the model weights under the
  terms on their model cards [2][3][8][9][11][12].
- **Obtained separately:** weights, container images, and toolchains are
  downloaded during installation and are never bundled with the repository.
