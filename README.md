# Local LLM setup

This repository records how one desktop computer runs text, search, and picture tools on its own, without a cloud service or an internet connection. It lists the exact programs, files, and settings that worked together so the same setup can be rebuilt on a similar machine. Each claim is backed by a check, and steps that were never run are marked as untested.

## Setup at a glance

One desktop, two 16 GB cards, and no cloud service: the llama.cpp router serves two Swift profiles and Strata serves Qwen4. Search, crawl, and image generation are optional additions.

### Hardware

| Component | What is in the machine |
| --- | --- |
| CPU | Intel Core i5-12600K, 10 cores and 16 threads |
| Memory | 31 GiB RAM |
| GPU 0 | NVIDIA GeForce RTX 4080, 16 GB, compute 8.9 (display card) |
| GPU 1 | NVIDIA GeForce RTX 5060 Ti, 16 GB, compute 12.0 |
| GPU link | PCIe, no NVLink |
| Driver and CUDA | NVIDIA 620.70.06 open kernel module; CUDA 13.2 |
| Operating system | Nobara 44 (Fedora-based KDE), kernel 7.3.4, x86_64 |
| Storage | 110 GB for the text setup, 150 GB with image generation |

### Models and engines

| Role | Model and quant | Engine | Context | KV cache | Split and extras |
| --- | --- | --- | --- | --- | --- |
| Default text | Swift 1.5 Qwen3.8-27B, Q4_K_S (16.4 GB) | llama.cpp `a274a3948`, build 12992 | 217,088 tokens | q8_0 K / q5_1 V | 28:36 layer split, MTP 3 draft tokens, `127.0.0.1:8080`, nothing loaded until a request |
| Vision | Swift 1.5 Qwen3.8-27B, Q4_K_S weights plus F16 projector (928 MB) | llama.cpp `a274a3948`, build 12992 | 180,224 tokens | q8_0 K / q5_1 V | 28:36 layer split, image input, same router |
| Qwen4 | Qwen4-35B-A3B, QUASAR Q6_K (30.6 GB) plus official Q8_0 engram table (21.76 GB, read from NVMe) | Strata `qwen4-opt` `a8f45982` | 131,072 tokens | int8 | K=22 layer split, MTP spec 4, `127.0.0.1:8090` |

### Measured results

| Model and conditions | Prefill | Decode | Wall time | Free VRAM after the run |
| --- | ---: | ---: | ---: | --- |
| Qwen4-35B-A3B Q6_K, one fresh 126,350-token prompt, 256 output tokens, K=22 split | 4,095 tok/s | 59.6 tok/s | 32.1 s | 1,149 MiB on the 4080, 1,174 MiB on the 5060 Ti |
| Same Qwen4 Q6_K run with the automatic K=31 split | 3,347 tok/s | 49.5 tok/s | 39.2 s | 1,055 MiB on the 4080, 4,724 MiB on the 5060 Ti |

The manual K=22 split is faster and leaves both cards near 1.1 GiB free. No Swift prefill or decode numbers were recorded in this repository.

### Optional services and clients

| Part | Setup |
| --- | --- |
| Search and crawl | SearXNG 2026.9.25-12f8b6515 on `127.0.0.1:8888` and Crawl4AI 0.9.4 on `127.0.0.1:11235`, rootless Podman |
| Image generation | ComfyUI 0.37.0 on `127.0.0.1:8188`, Sakura Qwen Image 2.1 Turbo Q4_K_M diffusion with BF16 encoder on the RTX 5060 Ti, on demand |
| Clients | Any OpenAI-compatible client; the recorded deployment uses DSH and Pi, neither included here. The AgentLAN Android app connects to the DSH and Pi hosts over the LAN; see [ThomasTZh/AgentLAN](https://github.com/ThomasTZh/AgentLAN) |

```mermaid
flowchart TB
    client["Clients: DSH, Pi, scripts<br/>AgentLAN phone app via DSH/Pi hosts"]
    subgraph host["One desktop: RTX 4080 16 GB + RTX 5060 Ti 16 GB"]
        router["llama.cpp router :8080<br/>Swift text 217,088 tokens<br/>Swift vision 180,224 tokens"]
        strata["Strata :8090<br/>Qwen4 Q6_K 131,072 tokens"]
        comfy["ComfyUI :8188<br/>image generation"]
        gw["MCP web gateway<br/>not included"]
        search["SearXNG :8888"]
        crawl["Crawl4AI :11235"]
    end
    client -->|chat and vision| router
    client -->|chat| strata
    client -->|images| comfy
    client -->|web tools| gw
    gw --> search
    gw --> crawl
```

The router and Strata both use the pair of cards; Strata and image generation do not run while the other holds the second card. All local-model services listen on loopback. DSH and Pi are separate hosts outside this repository; AgentLAN connects to those hosts over the LAN, not directly to the model endpoints.

## Purpose and gaps

The repository exists so that a working local-AI deployment can be rebuilt from a written record instead of from a running machine.

- **Gap:** upstream documentation covers each component in isolation [1]-[6][10]. It does not pin the engine build, weight revisions, hashes, and container versions that worked together on two 16 GB cards, and it does not separate claims that were checked from claims that were not.
- **Approach:** publish those pinned identifiers, a scripted recipe under [`setup/`](setup/README.md), and verification records that mark what was not run.

## Features

- **Text and vision inference:** `bash setup/router/start-router.sh` starts a llama.cpp router on `127.0.0.1:8080` with two Swift profiles. Nothing is preloaded, and a request loads only the model it names.
- **Qwen4 on a second engine:** Strata `qwen4-opt` [10] serves Qwen4-35B-A3B QUASAR Q6_K at 131,072 tokens with an int8 cache. The official Q8 engram table stays on NVMe, and the Qwen4 build, conversions, and server settings are recorded under [`setup/strata/`](setup/strata/README.md). Qwen4 runs on Strata only; llama.cpp was measured with the older Q4 weights and ran out of display-card reserve above 262,144 tokens. The limits and measurements are in [`verification/qwen4-q6k-128k.md`](verification/qwen4-q6k-128k.md).
- **Private search and crawl:** `bash setup/web-stack/install-web-stack.sh` installs SearXNG [5] on `8888` and Crawl4AI [6] on `11235` in rootless Podman. Both units wait for host network readiness before starting. The recorded client exposes them as `web_search`, `web_fetch`, and `web_crawl` through a gateway that is not included here.
- **Phone client (separate repository):** The AgentLAN Android app connects to DSH and Pi hosts on the LAN and reaches the model endpoints through those hosts. It is not included here; see [ThomasTZh/AgentLAN](https://github.com/ThomasTZh/AgentLAN).
- **On-demand image generation:** [`setup/image-gen/README.md`](setup/image-gen/README.md) records ComfyUI [4] with Sakura Qwen Image 2.1 Turbo [3] on the second card, started and stopped independently of inference.
- **Rebuild and check:** `bash setup/preflight.sh`, `setup/build-llama.sh`, `setup/download-models.sh`, `setup/router/install-router.sh`, `setup/router/start-router.sh`, and `setup/verify.sh` cover the llama.cpp core; `verify.sh --load` forces a short generation. The core takes about an hour, mostly build and download.
- **Menu entry for start and stop:** `bash launchers/install-launcher.sh` adds one application-menu entry that starts the same router and stops it cleanly with Ctrl+C. It opens no browser; `bash launchers/uninstall-launcher.sh` removes the entry and wrapper.

## Not for / limitations

- **Not for one 16 GB card.** The catalogue assumes roughly 30 GB across two cards; one 16 GB card cannot hold the default profile, and one 24 GB card would need a shorter context. The Q6_K profile on Strata is the tightest and sets that ceiling.
- **Two engines, one model at a time.** Strata holds about 30.6 GB of model data while it runs, so it and the router cannot both serve models; the same applies to photo editing while Strata is loaded.
- **One Qwen4 engine, and it is a fork.** Strata is a single maintainer's branch with no releases; if it breaks, Qwen4 is unavailable until it is rebuilt. The engine choice and its measurements are recorded rather than assumed.
- **Not a multi-user service.** Every local-model service binds to `127.0.0.1`. DSH and Pi hosts are outside this repository; AgentLAN exposes those hosts on the LAN. One model is resident at a time, and a request that switches profiles waits for the load.
- **Clients and gateway are outside the tree.** The MCP gateway that exposes the search services as `web_search`, `web_fetch`, and `web_crawl`, the DSH and Pi client configurations, and the AgentLAN phone app are separate work not included here; the recorded search and crawl services are plain HTTP endpoints at `8888` and `11235`.
- **Speed numbers cover one model.** Prefill and decode were measured for Qwen4 Q6_K on Strata; the Swift profiles have no measured speeds in this repository. The eight-task quality suite was saturated, so it does not separate Q6 from the retired Q4.
- **Some checks could not run.** PCIe topology and peer-access tests need NVIDIA device nodes that the recording shell did not have. GPU memory in use was read from `nvidia-smi` for this release.
- **Not everything was executed.** A clean-machine run of the full sequence, the downloads themselves, the Podman install path, and starting ComfyUI were not run. The scripted recipe and its checks were run from a copy of this tree against the recorded build and weights, not from an empty machine. The launcher was run from a copy of this tree with the recorded build and weights; a clean-machine run and a literal file-manager double click were not repeated. Details are in [`setup/README.md`](setup/README.md) and the verification records.
- **The image model's recorded revision no longer resolves.** The Sakura repository history moved after download; the repository head has the three assets at the recorded sizes, and the hashes in [`image-gen/manifest.json`](image-gen/manifest.json) remain the integrity check.
- **Weights and container images are not redistributed.** They are fetched from upstream under their own licences; see [Licenses](#licenses).
- **No orchestration or remote access in this repository.** This is a single-workstation setup, not a cluster or a hosted service. Phone access is provided by the separate AgentLAN app through the DSH/Pi hosts.

## Reproduction environment

| Component | Requirement |
| --- | --- |
| Operating system | Nobara 44 (Fedora-based KDE), kernel 7.3.4, x86_64 |
| Language/compiler | `g++` and CMake for the llama.cpp build; CUDA toolkit 13.2 (`nvcc` V13.2.51); Python 3.13 for the image stack |
| Hardware | Intel i5-12600K, 10 cores and 16 threads, 31 GiB RAM; RTX 4080 16 GB (Ada, compute 8.9) and RTX 5060 Ti 16 GB (Blackwell, compute 12.0), no NVLink; NVIDIA 620.70.06 open kernel module |
| Libraries | llama.cpp `1.1.1-dev` build 12992 at commit `a274a3948`; Strata `qwen4-opt` `a8f45982` [10]; CUDA 13.2; PyTorch 2.13.0+cu130; ComfyUI 0.37.0; ComfyUI-GGUF `373048b` |
| Disk and tools | 110 GB for text, 150 GB with image generation; rootless Podman for the optional web stack; `cmake`, `g++`, `git`, `python3`, `curl`, and the `hf` CLI |
| Input | None. The recipe downloads about 73 GB of weights and verifies six SHA-256 values |

## Install and run

Run from the repository root. The recipe installs into `AI_HOME`, default `~/local-llm-setup`.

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

# 4. verify endpoints, catalogue, hashes, and the optional stacks when present; --load forces a generation
bash setup/verify.sh
bash setup/verify.sh --load
```

Optional additions:

```bash
# Qwen4 on Strata: build, conversions, and server settings, see setup/strata/README.md
bash setup/web-stack/install-web-stack.sh   # SearXNG and Crawl4AI
bash launchers/install-launcher.sh          # menu entry for the router
# image generation: see setup/image-gen/README.md
```

Expected output for the full recorded stack: `GET /v1/models` lists two ids with nothing loaded; `verify.sh` reports the router role, the Strata model at 131,072, both router ids, both web services, the readiness gate, and six matching weight hashes; `verify.sh --load` returns a short reply and exits 0. `verify.sh` checks Strata and the web stack even when they are not running, so start those services before expecting a pass; otherwise it reports them as failures. Requirements, per-card tuning, and the exact unexecuted steps are in [`setup/README.md`](setup/README.md).

## Layout

| Component | Path | Contents | Class |
| --- | --- | --- | --- |
| Project description | `README.md` | This page | Original |
| Licence | `LICENSE` | MIT for the original files, with the covered paths listed inside | Original |
| Third-party record | `THIRD_PARTY.md` | Upstream projects, revisions, licences, changes, and what was removed | Original |
| Rebuild recipe | `setup/` | Preflight, engine build, pinned downloads, router preset and launcher, web-stack and image-gen instructions, client examples, Strata recipe, and `verify.sh` | Original |
| Launcher | `launchers/` | Router supervisor, menu installer, uninstaller, and usage note | Original |
| Profile record | `config/profiles.json` | Swift profiles, context, cache, split, draft tokens, build pin; paths and device identifiers removed | Original |
| Weight record | `models/manifest.json` | Repositories, revisions, byte counts, and SHA-256 hashes | Original |
| Container record | `web-stack/images.json` | SearXNG and Crawl4AI versions and tags; digests omitted | Original |
| Image stack record | `image-gen/manifest.json` | ComfyUI revisions and asset hashes | Original |
| Verification records | `verification/` | Catalogue and hashes, Qwen4 Q6_K at 128K, and web-stack boot readiness | Original |
| Tool patches | `patches/` | Two small fixes for Strata's conversion tools, as diffs against the pinned fork | Modified third-party |
| llama.cpp | — | Build 12992 at commit `a274a3948`; MIT [1] | Third-party |
| Swift 1.5 Qwen3.8-27B | — | Revision `a1614465`; Q4_K_S weights plus F16 projector [2] | Third-party |
| Qwen4-35B-A3B QUASAR Q6_K | — | Main shard from QUASAR QAT [11], official Q8 engram table [12], Unsloth MTP head and projector [8], on the Qwen4 base [9] | Third-party |
| Strata and its `qwen4-opt` fork | — | Engine `a8f45982`; MIT [10] | Third-party |
| Sakura Qwen Image 2.1 Turbo | — | Revision `583e2bf9` at download time; the Hub history has since moved; Qwen Research Licence [3] | Third-party |
| ComfyUI and ComfyUI-GGUF | — | 0.37.0 and `373048b`; GPL-3.0 and Apache-2.0 [4] | Third-party |
| SearXNG | — | 2026.9.25; AGPL-3.0 [5] | Third-party |
| Crawl4AI | — | 0.9.4; Apache-2.0 [6] | Third-party |

Third-party attribution and patch reconstruction are in [THIRD_PARTY.md](THIRD_PARTY.md).

## Results

| Check | Conditions | Result |
| --- | --- | --- |
| Weight integrity | Six files on disk against [`models/manifest.json`](models/manifest.json); `setup/download-models.sh` writes the checksums | All match; SHA-256 prefixes `46a360c2…`, `daa1116c…`, `2f3ee12f…`, `09ee7bbe…`, `d40e5a44…`, `3805de49…` |
| Engine build | Server build info from the running router; commit `a274a3948`, CUDA 13.2, arches 8.9 and 12.0 | `b12992-a274a3948` reports from the server, with no patch applied; the recipe builds the same commit |
| Router preset | `bash setup/router/install-router.sh` rendered into a scratch `AI_HOME` | `models.ini` written, all referenced files present, three sections |
| Model catalogue | `GET /v1/models` on the release-tree router at an alternate port | Two ids, both unloaded |
| Recipe checks | `bash setup/verify.sh --load` against that router | Pass: router role, two ids, six weight hashes, both web services, readiness gate, and generation replies. The first run failed the Swift generation step because a 16-token budget was consumed by reasoning; the budget is now 64 |
| Launcher | Release-tree copy with `AI_HOME` pointing at the recorded build and weights; `bash -n`, `python3 -m py_compile`, `desktop-file-validate`, a start/stop run, and the uninstaller. The launcher files are unchanged since this check. | Pass: started idle with `/health` returning 200; one Ctrl+C exited 0 and closed the port and process group; the desktop entry validated; the uninstaller removed the entry and wrapper |
| Other Swift profiles on the new engine | One short turn each, plus an image turn for the vision profile | All answered; thinking separated from content |
| Qwen4 Q6_K at 128K | One fresh 126,350-token prompt, 256 output tokens, K=22 split | 4,095 tok/s prefill, 59.6 tok/s decode, 32.1 s wall; 1,149 MiB free on the 4080 and 1,174 MiB on the 5060 Ti; 0.0 MiB engine writes |
| Qwen4 split comparison | Automatic K=31 versus manual K=22 at 128K | Auto: 3,347 tok/s prefill, 49.5 tok/s decode, 1,055/4,724 MiB free. K=22: 4,095/59.6, 1,149/1,174 MiB free |
| Qwen4 quality suite | Eight tasks, three repeats, DSH headless | 24/24 valid runs on both Q6 and the retired Q4 control; saturated. External QUASAR protocol: 96.36% top-1 for Q6 against 93.20% for Q4 |
| Qwen4 vision | CPU encoder | Test image described correctly; 0 VRAM for the encoder |
| Upstream links | One request per model repository | All model pages resolve; the recorded Sakura revision no longer resolves after the Hub history moved, while its repository head has assets at the recorded sizes |

Not run: a clean-machine execution of the recipe, the downloads themselves, the Podman install path, starting ComfyUI, and multi-hour sessions. The quality suite was run; see [`verification/qwen4-q6k-128k.md`](verification/qwen4-q6k-128k.md). Evidence for the catalogue, weight-integrity, and preset rows is in [`verification/catalogue-and-hashes.md`](verification/catalogue-and-hashes.md).

## Acknowledgements

- The llama.cpp [1] authors for the engine, and the model publishers [2][8][9][11][12] for weights.
- Qwen published Qwen4-35B-A3B; QUASAR QAT published the Q6_K conversion, the `strata-engine` repository supplies the Q8 engram table, and Unsloth supplies the MTP head and projector [8][9][11][12]; Strata and its fork provide the second engine [10].
- Sakura Qwen Image 2.1 Turbo [3] builds on Qwen-Image-2.1-Turbo [7]; both are used under the Qwen Research Licence.
- The ComfyUI and ComfyUI-GGUF maintainers [4], SearXNG [5], and Crawl4AI [6] provide the runtimes behind the optional stacks.
- DSH and Pi act as clients in the recorded deployment; neither is distributed here.
- See [THIRD_PARTY.md](THIRD_PARTY.md) for complete attribution and the two patches.

## References

1. ggml-org. *llama.cpp*, commit `a274a3948fa5c917d54a3f28fe8af74bca513688`, MIT Licence. <https://github.com/ggml-org/llama.cpp/commit/a274a3948fa5c917d54a3f28fe8af74bca513688>
2. ukisai. *Swift-1.5-Qwen3.8-27B-GGUF*, revision `a1614465cfa35d04d3e8575d713fa779662b5eab`; licence as stated on the model card. <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF/tree/a1614465cfa35d04d3e8575d713fa779662b5eab>
3. webmp3. *Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF*, revision `583e2bf97f2df7b6e194df07a2f4d8185d7989c1` at download time (the repository history has since moved); Qwen Research Licence. <https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF>
4. Comfy-Org. *ComfyUI* 0.37.0, commit `73c9bad4d21e7addbe1d13bc92eee0f1431b017d`, GPL-3.0. <https://github.com/Comfy-Org/ComfyUI/releases/tag/v0.37.0>; leejet. *ComfyUI-GGUF*, commit `373048b8403a7820620065210a691263d4da0a61`, Apache-2.0. <https://github.com/leejet/ComfyUI-GGUF/commit/373048b8403a7820620065210a691263d4da0a61>
5. SearXNG. *SearXNG* 2026.9.25, AGPL-3.0; container `ghcr.io/searxng/searxng`. <https://github.com/searxng/searxng/pkgs/container/searxng>
6. UncleCode. *Crawl4AI* 0.9.4, Apache-2.0; image `docker.io/unclecode/crawl4ai`. <https://hub.docker.com/r/unclecode/crawl4ai/tags?name=0.9.4>
7. Qwen. *Qwen-Image-2.1-Turbo*, base model for [3]. <https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo>
8. Unsloth. *Qwen4-35B-A3B-GGUF*, projector at revision `85a51187d937d87d799be9a10fa30732ee31432c`; the updated MTP head on `main`; Apache-2.0. <https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF>
9. Qwen. *Qwen4-35B-A3B*, Apache-2.0. <https://huggingface.co/Qwen/Qwen4-35B-A3B>
10. Niko1221. *Strata*, MIT, <https://github.com/Niko1221/Strata>; the `qwen4-opt` fork at <https://github.com/alesha-pro/Strata>, commit `a8f45982ba0c63d767e16536334919e94bac1e0b`.
11. QUASAR QAT. *Qwen4-35B-A3B-GGUF*, Q6_K main shard on `main` at download time, model file SHA-256 `2f3ee12f698689d7e0c19a0292a0d03c29dbac47033e9c37b7afef570813314e`; Apache-2.0. <https://huggingface.co/QUASAR-QAT/Qwen4-35B-A3B-GGUF>
12. strata-engine. *Qwen4-35B-A3B-Strata*, Q8_0 engram table on `main` at download time, model file SHA-256 `d40e5a44c5859d1a9c215c219feb1108d212898f8f3b74565703e3147d7bbf56`; Apache-2.0. <https://huggingface.co/strata-engine/Qwen4-35B-A3B-Strata>

## Licenses

- **Original files:** MIT, see [LICENSE](LICENSE), which lists every path it covers. This repository grants no rights over third-party material.
- **The patches:** the two files under `patches/` change Strata's Python tools, which are MIT licensed; they are attributed in [THIRD_PARTY.md](THIRD_PARTY.md).
- **Third-party components:** not redistributed here. Each keeps its upstream licence: llama.cpp MIT [1], Strata MIT [10], ComfyUI GPL-3.0 and ComfyUI-GGUF Apache-2.0 [4], SearXNG AGPL-3.0 [5], Crawl4AI Apache-2.0 [6], and the model weights under the terms on their model cards [2][3][8][9][11][12].
- **Obtained separately:** weights, container images, toolchains, and clients are downloaded or installed by the user and are never bundled with the repository.
