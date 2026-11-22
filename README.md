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
  holds four profiles and loads one at a time.
- **Long context on 30 GB:** 217,088 tokens for text, 180,224 for the first
  vision profile, and 196,608 for the second, using Q8_0 or Q5_1 caches and
  explicit layer splits.
- **A second model family:** Inkling-2-Mini at 196,608 tokens [10][11], which
  needs a newer engine plus one small patch [12] and answers more slowly than the
  others; its measured limits are in
  [`verification/inkling-context-ladder.md`](verification/inkling-context-ladder.md).
- **Zero idle VRAM:** nothing is preloaded; `GET /v1/models` lists four ids and
  a request loads only the model it names.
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
  would need a shorter context. The Inkling profile is the tightest of the four
  and sets that ceiling.
- **A slow way to read a long document.** Filling a full 196,608-token window
  takes about half an hour and then answers at around 14 tokens per second.
  Speed at short context is roughly 21 tokens per second.
- **Not a multi-user service.** Every service binds to loopback except the
  second DSH preset on `3081`. One model is resident at a time, and a request
  that switches profiles waits for the load.
- **Speed numbers cover one profile.** Prefill and decode were measured for
  Inkling only, and answer quality at long context was not measured for any
  profile. There are no accuracy benchmarks here.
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
| Libraries | llama.cpp `1.0.0-dev` build 12636 at commit `8d60873df` plus one patch [12], PyTorch 2.13.0+cu130, ComfyUI 0.37.0, ComfyUI-GGUF `373048b` |
| Input | None. The recipe downloads about 51 GB of weights and verifies six SHA-256 values |

## Install and run

Run from the repository root. The recipe installs into `AI_HOME`, default
`~/local-llm-setup`.

```bash
export AI_HOME="$HOME/local-llm-setup"

# 0. check GPUs, toolkit, disk, and memory; changes nothing
bash setup/preflight.sh

# 1. build llama.cpp at the pinned commit, apply the mask patch, compile
bash setup/build-llama.sh

# 2. fetch about 51 GB of weights and verify six SHA-256 values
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
installed, and six matching weight hashes; `verify.sh --load` returns a short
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
| Mask patch | `patches/inkling2-mask-chunks-32752.patch` | The one upstream change, as a diff against the pinned revision | Modified third-party |
| llama.cpp | — | Build 12636, commit `8d60873df`; MIT [1] | Third-party |
| Swift 1.5 Qwen3.8-27B | — | Revision `a1614465`, Q4_K_S weights plus F16 projector [2] | Third-party |
| Gemma-4-31B QAT Q4_0 | — | Revision `053a14ea` [3], with the canonical chat template from `google/gemma-4-31B-it` [4] | Third-party |
| Inkling-2-Mini | — | Revision `45fd0876`, UD-IQ4_XS weights plus F16 projector [10], converted from the original checkpoint [11] | Third-party |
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
| Weight integrity | Five weight files on disk against [`models/manifest.json`](models/manifest.json), plus the chat template | 5/5 weights match; prefixes `46a360c2…`, `daa1116c…`, `b51c17e9…`, `374970bf…`, `3bff75ff…`; template `ae53464b…` matches |
| Engine build | Pinned commit plus the mask patch, CUDA 13.2, arches 8.9 and 12.0 | `1.0.0-dev (build 12636)`; patch hash checked before it is applied |
| Router preset | Rendered by `install-router.sh` into a scratch `AI_HOME` | `models.ini` written, all referenced files present, four sections |
| Model catalogue | Release-tree router on an alternate port | Four ids, all unloaded |
| Recipe checks | `setup/verify.sh --load` against that router | Pass: router role, four ids, six weight hashes, both web services, readiness gate, one generation. The first run failed the generation step because a 16-token budget was consumed by reasoning; the budget is now 64 |
| Inkling ceiling | Load probes from 262,144 down, then a full-window soak | 196,608 is the highest that loads; 200,704 leaves 244 MiB and is rejected; 208K and above run out of memory |
| Inkling full window | 194,613 tokens, Q8_0 caches, `10,38`, micro-batch 256 | Prefill 1,751 s (111 tok/s at depth), decode 13.7 tok/s, three turns, no allocation errors |
| Inkling at 176K | 178,214 tokens, same settings | Prefill 1,533 s (117 tok/s), decode 14.8 tok/s |
| Inkling vision | Image turn at 196,608 with the projector on the first card | Correct description of a real screenshot; 1,306 prompt tokens including the image |
| Other profiles on the new engine | One short turn each, plus an image turn for the vision profile | All answered; thinking separated from content |
| Speculative drafter | Inkling's published drafter file | Does not load: the file carries a padded vocabulary the engine does not expect. Deployed with `spec-type = none` |
| Upstream links | One request per model repository | All resolve at the recorded revisions |

Not run: a clean-machine execution of the recipe, the Podman install path,
starting ComfyUI, and any answer-quality benchmark. Multi-hour sessions were not
exercised.

## Acknowledgements

- The llama.cpp [1] authors for the engine, including the mask-chunking change
  published as a patch here [12], and the model publishers [2][3][4][10][11] for
  weights and chat templates.
- Thinking Machines Lab published Inkling-2-Mini; Unsloth published the GGUF
  conversion this recipe fetches [10][11].
- Sakura Qwen Image 2.1 Turbo [5] builds on Qwen-Image-2.1-Turbo [9]; both are
  used under the Qwen Research Licence.
- The ComfyUI and ComfyUI-GGUF maintainers [6], SearXNG [7], and Crawl4AI [8]
  provide the runtimes behind the optional stacks.
- DSH and Pi act as clients in the recorded deployment; neither is distributed
  here.

## References

1. ggml-org. *llama.cpp*, commit `8d60873dfb8619f2b5ed31adfbab07cccb40db5c`, MIT Licence. <https://github.com/ggml-org/llama.cpp/commit/8d60873dfb8619f2b5ed31adfbab07cccb40db5c>
2. ukisai. *Swift-1.5-Qwen3.8-27B-GGUF*, revision `a1614465cfa35d04d3e8575d713fa779662b5eab`; licence as stated on the model card. <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF/tree/a1614465cfa35d04d3e8575d713fa779662b5eab>
3. llmfan46. *gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF*, revision `053a14eaa2fb22e77f139d1adc5cb31960348765`, Apache-2.0. <https://huggingface.co/llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF/tree/053a14eaa2fb22e77f139d1adc5cb31960348765>
4. Google. *gemma-4-31B-it*, revision `842da3794eaa0b77d5f08bae87a17459d91ff475`, `chat_template.jinja`. <https://huggingface.co/google/gemma-4-31B-it/tree/842da3794eaa0b77d5f08bae87a17459d91ff475>
5. webmp3. *Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF*, revision `583e2bf97f2df7b6e194df07a2f4d8185d7989c1`, Qwen Research Licence. <https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF>
6. Comfy-Org. *ComfyUI* 0.37.0, commit `73c9bad4d21e7addbe1d13bc92eee0f1431b017d`, GPL-3.0. <https://github.com/Comfy-Org/ComfyUI/releases/tag/v0.37.0>; leejet. *ComfyUI-GGUF*, commit `373048b8403a7820620065210a691263d4da0a61`, Apache-2.0. <https://github.com/leejet/ComfyUI-GGUF/commit/373048b8403a7820620065210a691263d4da0a61>
7. SearXNG. *SearXNG* 2026.9.25, AGPL-3.0; container `ghcr.io/searxng/searxng`. <https://github.com/searxng/searxng/pkgs/container/searxng>
8. UncleCode. *Crawl4AI* 0.9.4, Apache-2.0; image `docker.io/unclecode/crawl4ai`. <https://hub.docker.com/r/unclecode/crawl4ai/tags?name=0.9.4>
9. Qwen. *Qwen-Image-2.1-Turbo*, base model for [5]. <https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo>
10. Unsloth. *Inkling-2-Mini-GGUF*, revision `45fd08764f2b0bf16b03a5483a80e5c7aaec8772`, Apache-2.0. <https://huggingface.co/unsloth/Inkling-2-Mini-GGUF/tree/45fd08764f2b0bf16b03a5483a80e5c7aaec8772>
11. Thinking Machines Lab. *Inkling-2-Mini*, Apache-2.0. <https://huggingface.co/thinkingmachines/Inkling-2-Mini>
12. ggml-org. *llama.cpp pull request 32752*, "Inkling 2: build mask in chunks", MIT Licence. <https://github.com/ggml-org/llama.cpp/pull/32752>

## Licenses

- **Original files:** MIT, see [`LICENSE`](LICENSE), which lists every path it
  covers. This repository grants no rights over third-party material.
- **The patch:** `patches/inkling2-mask-chunks-32752.patch` changes llama.cpp,
  which is MIT licensed; the change is authored upstream and is attributed in
  [`THIRD_PARTY.md`](THIRD_PARTY.md).
- **Third-party components:** not redistributed here. Each keeps its upstream
  licence: llama.cpp MIT [1], ComfyUI GPL-3.0 [6], ComfyUI-GGUF Apache-2.0 [6],
  SearXNG AGPL-3.0 [7], Crawl4AI Apache-2.0 [8], and the model weights under the
  terms on their model cards [2][3][4][5][10][11].
- **Obtained separately:** weights, container images, and toolchains are
  downloaded during installation and are never bundled with the repository.
