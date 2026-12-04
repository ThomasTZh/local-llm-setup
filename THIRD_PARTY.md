# Third-party components

Nothing in this repository is copied from another project, with one deliberate
exception: a patch that changes upstream code, kept as a diff. Weights, container
images, toolchains, and the client applications are fetched or installed by the
reader and are never bundled here.

## Modified upstream: Strata's conversion tools

| Field | Value |
| --- | --- |
| Project | Strata |
| Upstream | <https://github.com/Niko1221/Strata> |
| Fork | <https://github.com/alesha-pro/Strata>, branch `qwen4-opt` |
| Pinned revision | `a8f45982ba0c63d767e16536334919e94bac1e0b` |
| Licence | MIT |
| Changes | `patches/iq_pack-rec-none.patch`, `patches/make_profile-n-layer.patch` |

What the changes do:

- `iq_pack.py` crashed twice while packing Qwen4: once spreading a `None` conversion
  record (`'NoneType' object is not a mapping`) and once reading `r["exact"]` from a
  record that never had it (`KeyError: 'exact'`). Pure byte-slice records now carry
  `method`, `dst_type`, `exact` and `max_abs_err`.
- `make_profile.py` hardcodes the 48 layers of the other model family and offers no
  `--n-layer` flag, so its output (48x256) is rejected by the engine for a 40-layer
  model. The patch adds the flag.

Both are small, local, and belong upstream. They are distributed as diffs rather
than whole files so the change stays reviewable.

To reconstruct the tools:

```bash
git clone --branch qwen4-opt https://github.com/alesha-pro/Strata.git strata
cd strata
git apply ../patches/iq_pack-rec-none.patch ../patches/make_profile-n-layer.patch
```

The engine itself is built from that same commit; its build flags are in
[`setup/strata/README.md`](setup/strata/README.md).

## Unmodified upstream: model weights

| Component | Project | Revision | Licence |
| --- | --- | --- | --- |
| Swift 1.5 Qwen3.8-27B | [ukisai/Swift-1.5-Qwen3.8-27B-GGUF](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF) | `a1614465cfa35d04d3e8575d713fa779662b5eab` | as stated on the model card |
| Gemma-4-31B QAT Q4_0 | [llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF](https://huggingface.co/llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF) | `053a14eaa2fb22e77f139d1adc5cb31960348765` | Apache-2.0 |
| Gemma chat template | [google/gemma-4-31B-it](https://huggingface.co/google/gemma-4-31B-it) | `842da3794eaa0b77d5f08bae87a17459d91ff475` | as stated on the model card |
| Qwen4-35B-A3B (GGUF) | [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | `85a51187d937d87d799be9a10fa30732ee31432c` | Apache-2.0 |
| Qwen4-35B-A3B (source) | [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) | upstream of the GGUF conversion | Apache-2.0 |
| Sakura Qwen Image 2.1 Turbo | [webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF](https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF) | `583e2bf9` at download time; the hub history has since moved | Qwen Research Licence |
| Qwen-Image-2.1-Turbo | [Qwen/Qwen-Image-2.1-Turbo](https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo) | base model | Qwen Research Licence |

Qwen4 ships as two shards: 20.5 GB of weights and 11.5 GB of 20-billion-parameter
engram table. Both are fetched and kept, because the llama.cpp path needs both while
the Strata path reads the second shard as its `--ple-gguf` and derives a trunk view
from the first. The same repository also ships an MTP sidecar, fetched for Strata's
runtime pack.

## Unmodified upstream: runtimes and services

| Component | Version | Licence | Where |
| --- | --- | --- | --- |
| ComfyUI | 0.37.0, `73c9bad4` | GPL-3.0 | <https://github.com/Comfy-Org/ComfyUI> |
| ComfyUI-GGUF | `373048b8` | Apache-2.0 | <https://github.com/leejet/ComfyUI-GGUF> |
| SearXNG | 2026.9.25 | AGPL-3.0 | `ghcr.io/searxng/searxng` |
| Crawl4AI | 0.9.4 | Apache-2.0 | `docker.io/unclecode/crawl4ai` |
| Strata (upstream and the `qwen4-opt` fork) | `a8f45982` | MIT | <https://github.com/Niko1221/Strata> |
| PyTorch | 2.13.0+cu130 | BSD-3-Clause | <https://pytorch.org> |
| CUDA toolkit | 13.2 | NVIDIA toolkit licence | <https://developer.nvidia.com/cuda-toolkit> |
| NVIDIA driver | 620.70.06, open module | NVIDIA licence | <https://www.nvidia.com> |

## Clients, not distributed

DSH and Pi are used as clients against the router's OpenAI-compatible endpoint.
Neither is redistributed, and neither is required: any client that accepts a base
URL and a model id works. The templates under `setup/clients/` are configuration
examples written here, not upstream files.

## Removed from earlier versions of this record

- **Ollama** was part of the recorded deployment and appeared in an earlier version.
  It is gone from the machine and from this repository; nothing here installs or
  calls it.
- **Inkling-2-Mini** was served here for a few weeks and is retired. No script,
  manifest, or catalogue entry in this repository uses it; the measurements it
  produced are kept only in the local plan and ledger, not in this release.
