# Local LLM setup

This repository records how to run several AI tools on one desktop computer, with
no cloud service and no internet connection. It lists the exact programs, files,
and settings that worked together, so the same setup can be rebuilt on a similar
machine. Each claim is backed by a check, and steps that were never run are
marked as untested.

## Purpose and gaps

The repository exists so that a working local-AI deployment can be rebuilt from
a written record instead of from a running machine.

- **Gap:** upstream documentation covers each component in isolation [1][2][5].
  It does not pin the engine build, weight revisions, hashes, and container
  versions that worked together on two GPUs, and it does not separate claims
  that were checked from claims that were not.
- **Approach:** publish those pinned identifiers, a scripted recipe under
  [`setup/`](setup/README.md), and verification records that mark what was not
  run.

## Features

- **Text and vision inference:** a llama.cpp [1] router on `127.0.0.1:8080`
  holds three profiles and loads one at a time, and a second engine serves the long-context model.
- **Long context on 30 GB:** 217,088 tokens for text and 180,224 for vision on the
  router, and **458,752 tokens** for Qwen4-35B-A3B on a second engine, Strata, with an
  int8 cache. Qwen4 runs there only; llama.cpp was measured as its fallback but runs
  out of display-card reserve above 262,144 tokens.
- **A second model family, served two ways:** Qwen4-35B-A3B [10][11] runs at
  458,752 tokens on Strata [12] in UD-Q4_K_M. llama.cpp serves the other three
  profiles only.
  Measured limits and the comparison are in
  [`verification/qwen4-context-ladder.md`](verification/qwen4-context-ladder.md);
  the Strata recipe is under [`setup/strata/`](setup/strata/README.md).
- **Zero idle VRAM on the router:** nothing is preloaded; `GET /v1/models` lists
  four ids and a request loads only the model it names. Strata loads its model when
  it starts and is launched on demand.
- **Private search and crawl:** SearXNG [7] on `8888` and Crawl4AI [8] on
  `11235`, both in rootless Podman containers, exposed as three tools
  (`web_search`, `web_fetch`, `web_crawl`); service start waits for host network
  readiness so a cold boot cannot leave a container without egress.
- **On-demand images:** ComfyUI [6] with Sakura Qwen Image 2.1 Turbo [5] on the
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
  would need a shorter context. The Qwen4 profile on Strata is the tightest and
  sets that ceiling.
- **Two engines, one at a time.** Strata holds about 24 GB for as long as it runs,
  so it and the router cannot both serve models; the same applies to photo editing
  while it is loaded.
- **One Qwen4 engine, and it is a fork.** Strata is a single maintainer's branch with
  no releases; if it breaks, Qwen4 is unavailable until it is rebuilt. The engine
  choice and its measurements are recorded rather than assumed.
- **Not a multi-user service.** Every service binds to loopback except the
  second DSH preset on `3081`. One model is resident at a time, and a request
  that switches profiles waits for the load.
- **Speed numbers cover one model.** Prefill and decode were measured for Qwen4 on
  both engines; the other profiles have no measured speeds here, and answer quality
  at long context was not measured for any of them.
- **Some checks could not run.** GPU memory in use, PCIe topology, and
  peer-access tests need NVIDIA device nodes that the recording shell did not
  have; the 16 GB figures are the rated capacity of each card.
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
| Libraries | llama.cpp `1.1.1-dev` build 12992 at commit `a274a3948`; Strata `qwen4-opt` `a8f45982` [12]; CUDA 13.2; PyTorch 2.13.0+cu130; ComfyUI 0.37.0; ComfyUI-GGUF `373048b` |
| Input | None. The recipe downloads about 64 GB of weights and verifies eight SHA-256 values |

## Install and run

Run from the repository root. The recipe installs into `AI_HOME`, default
`~/local-llm-setup`.

```bash
export AI_HOME="$HOME/local-llm-setup"

# 0. check GPUs, toolkit, disk, and memory; changes nothing
bash setup/preflight.sh

# 1. build llama.cpp at the pinned commit, apply the mask patch, compile
bash setup/build-llama.sh

# 2. fetch about 64 GB of weights and verify eight SHA-256 values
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

Expected output: `GET /v1/models` lists four ids with nothing loaded;
`verify.sh` reports the router, the four model ids, both web services when
installed, and eight matching weight hashes; `verify.sh --load` returns a short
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
| Launcher profiles | `config/profiles.json` | Context, cache, split, template, build pin, and patch settings; local paths and device identifiers removed | Original |
| Weight record | `models/manifest.json` | Repositories, revisions, byte counts, SHA-256 hashes | Original |
| Container record | `web-stack/images.json` | SearXNG and Crawl4AI versions and tags; digests omitted | Original |
| Image stack record | `image-gen/manifest.json` | ComfyUI revisions and asset hashes | Original |
| Verification records | `verification/` | What was checked, how, and what was not | Original |
| Tool patches | `patches/` | Two small fixes so the Strata conversion tools run, as diffs against the pinned fork | Modified third-party |
| Strata recipe | `setup/strata/` | Build flags that work, the three conversions, the server config, the measurements | Original |
| llama.cpp | — | Build 12992, commit `a274a3948`; MIT [1] | Third-party |
| Swift 1.5 Qwen3.8-27B | — | Revision `a1614465`, Q4_K_S weights plus F16 projector [2] | Third-party |
| Gemma-4-31B QAT Q4_0 | — | Revision `053a14ea` [3], with the canonical chat template from `google/gemma-4-31B-it` [4] | Third-party |
| Qwen4-35B-A3B | — | Revision `85a51187`, UD-Q4_K_M shards, MTP sidecar and F16 projector [10], converted from the original checkpoint [11] | Third-party |
| Strata and its `qwen4-opt` fork | — | Engine `a8f45982`; MIT [12] | Third-party |
| Sakura Qwen Image 2.1 Turbo | — | Revision `583e2bf9`, Qwen Research Licence [5] | Third-party |
| ComfyUI and ComfyUI-GGUF | — | 0.37.0 and `373048b`; GPL-3.0 and Apache-2.0 [6] | Third-party |
| SearXNG | — | 2026.9.25; AGPL-3.0 [7] | Third-party |
| Crawl4AI | — | 0.9.4; Apache-2.0 [8] | Third-party |

No upstream file is copied into this repository except the patch, which is a
reviewable diff. The third-party rows are fetched during installation and keep
their own licences. Full attribution and reconstruction steps are in
[`THIRD_PARTY.md`](THIRD_PARTY.md).

## Results

| Check | Conditions | Result |
| --- | --- | --- |
| Weight integrity | Eight weight files on disk against [`models/manifest.json`](models/manifest.json), plus the chat template | All match; prefixes `46a360c2…`, `daa1116c…`, `b51c17e9…`, `513d029c…`, `419b9385…`, `e726deb2…`, `397b01d2…`, `3805de49…`; template `ae53464b…` matches |
| Engine build | Pinned commit plus the mask patch, CUDA 13.2, arches 8.9 and 12.0 | `1.0.0-dev (build 12636)`; patch hash checked before it is applied |
| Router preset | Rendered by `install-router.sh` into a scratch `AI_HOME` | `models.ini` written, all referenced files present, four sections |
| Model catalogue | Release-tree router on an alternate port | Four ids, all unloaded |
| Recipe checks | `setup/verify.sh --load` against that router | Pass: router role, four ids, six weight hashes, both web services, readiness gate, one generation. The first run failed the generation step because a 16-token budget was consumed by reasoning; the budget is now 64 |
| Other profiles on the new engine | One short turn each, plus an image turn for the vision profile | All answered; thinking separated from content |
| Qwen4 context ladder (UD-Q4_K_M) | Nine rungs, 262,144 to 753,664, each with a full-window prompt and follow-up turns | All passed; 786,432 fails the display card's reserve. Deployment is fixed at 458,752: 4,140 tok/s prefill, 57.3 tok/s decode on a 455,718-token prompt |
| Qwen4 tuning A/B at 458,752 | Prefill chunk 8,192/16,384/32,768, expert cache auto vs 8,192, MTP min-p 0.35 vs 0.5, learned expert profile | No change cleared the bar: 16K gave +4.3% prefill and -9% decode, 32K cost 22% decode, the explicit cache did not fit, the learned profile did not reproduce |
| Engine comparison | Same 2,565-token prompt on both engines | Strata 1,329 tok/s prefill and 83.6 tok/s decode; llama.cpp 2,553 tok/s prefill and 54.9 tok/s decode, both far below their maximum contexts |
| Qwen4 vision | CPU encoder | Correct description of a real screenshot, 0 VRAM |
| Upstream links | One request per model repository | All resolve at the recorded revisions |

Not run: a clean-machine execution of the recipe, the Podman install path,
starting ComfyUI, and any answer-quality benchmark. Multi-hour sessions were not
exercised.

## Acknowledgements

- The llama.cpp [1] authors for the engine, and the model publishers [2][3][4][10][11]
  for weights and chat templates.
- Qwen published Qwen4-35B-A3B; Unsloth published the GGUF conversion this recipe
  fetches [10][11]; Strata and its fork provide the second engine [12].
- Sakura Qwen Image 2.1 Turbo [5] builds on Qwen-Image-2.1-Turbo [9]; both are
  used under the Qwen Research Licence.
- The ComfyUI and ComfyUI-GGUF maintainers [6], SearXNG [7], and Crawl4AI [8]
  provide the runtimes behind the optional stacks.
- DSH and Pi act as clients in the recorded deployment; neither is distributed
  here.

## References

1. ggml-org. *llama.cpp*, commit `a274a3948fa5c917d54a3f28fe8af74bca513688`, MIT Licence. <https://github.com/ggml-org/llama.cpp/commit/a274a3948fa5c917d54a3f28fe8af74bca513688>
2. ukisai. *Swift-1.5-Qwen3.8-27B-GGUF*, revision `a1614465cfa35d04d3e8575d713fa779662b5eab`; licence as stated on the model card. <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF/tree/a1614465cfa35d04d3e8575d713fa779662b5eab>
3. llmfan46. *gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF*, revision `053a14eaa2fb22e77f139d1adc5cb31960348765`, Apache-2.0. <https://huggingface.co/llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF/tree/053a14eaa2fb22e77f139d1adc5cb31960348765>
4. Google. *gemma-4-31B-it*, revision `842da3794eaa0b77d5f08bae87a17459d91ff475`, `chat_template.jinja`. <https://huggingface.co/google/gemma-4-31B-it/tree/842da3794eaa0b77d5f08bae87a17459d91ff475>
5. webmp3. *Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF*, revision `583e2bf97f2df7b6e194df07a2f4d8185d7989c1`, Qwen Research Licence. <https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF>
6. Comfy-Org. *ComfyUI* 0.37.0, commit `73c9bad4d21e7addbe1d13bc92eee0f1431b017d`, GPL-3.0. <https://github.com/Comfy-Org/ComfyUI/releases/tag/v0.37.0>; leejet. *ComfyUI-GGUF*, commit `373048b8403a7820620065210a691263d4da0a61`, Apache-2.0. <https://github.com/leejet/ComfyUI-GGUF/commit/373048b8403a7820620065210a691263d4da0a61>
7. SearXNG. *SearXNG* 2026.9.25, AGPL-3.0; container `ghcr.io/searxng/searxng`. <https://github.com/searxng/searxng/pkgs/container/searxng>
8. UncleCode. *Crawl4AI* 0.9.4, Apache-2.0; image `docker.io/unclecode/crawl4ai`. <https://hub.docker.com/r/unclecode/crawl4ai/tags?name=0.9.4>
9. Qwen. *Qwen-Image-2.1-Turbo*, base model for [5]. <https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo>
10. Unsloth. *Qwen4-35B-A3B-GGUF*, revision `85a51187d937d87d799be9a10fa30732ee31432c`, Apache-2.0. <https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/85a51187d937d87d799be9a10fa30732ee31432c>
11. Qwen. *Qwen4-35B-A3B*, Apache-2.0. <https://huggingface.co/Qwen/Qwen4-35B-A3B>
12. Niko1221. *Strata*, MIT, <https://github.com/Niko1221/Strata>; the `qwen4-opt` fork at <https://github.com/alesha-pro/Strata>, commit `a8f45982ba0c63d767e16536334919e94bac1e0b`.

## Licenses

- **Original files:** MIT, see [`LICENSE`](LICENSE), which lists every path it
  covers. This repository grants no rights over third-party material.
- **The patches:** the two files under `patches/` change Strata's Python tools,
  which are MIT licensed; they are attributed in [`THIRD_PARTY.md`](THIRD_PARTY.md).
- **Third-party components:** not redistributed here. Each keeps its upstream
  licence: llama.cpp MIT [1], ComfyUI GPL-3.0 [6], ComfyUI-GGUF Apache-2.0 [6],
  SearXNG AGPL-3.0 [7], Crawl4AI Apache-2.0 [8], and the model weights under the
  terms on their model cards [2][3][4][5][10][11].
- **Obtained separately:** weights, container images, and toolchains are
  downloaded during installation and are never bundled with the repository.
