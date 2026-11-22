# Third-party components

Nothing in this repository is copied from another project, with one deliberate
exception: a patch that changes upstream code, kept as a diff. Weights, container
images, toolchains, and the client applications are fetched or installed by the
reader and are never bundled here.

## Modified upstream: llama.cpp

| Field | Value |
| --- | --- |
| Project | llama.cpp |
| Upstream | <https://github.com/ggml-org/llama.cpp> |
| Pinned revision | `8d60873dfb8619f2b5ed31adfbab07cccb40db5c` |
| Licence | MIT |
| Change | `patches/inkling2-mask-chunks-32752.patch`, 192 lines |
| Change author | upstream pull request 32752, not this repository |
| Patch sha256 | `9327ad4082c3a3b2c1800c12070448a1ab2dd3f0cf2bf1070635c5a96e833256` |
| Files touched | `src/llama-graph.cpp`, `src/llama-graph.h`, `src/models/inkling2.cpp` |

What the change does: the relative-position attention bias used by the Inkling
architecture is built in 32-row chunks instead of one slab. It adds no operator,
changes no weights, no cache precision, and no sampling. It exists because the
stock build asks for an 18 GiB compute buffer at 180,224 tokens and cannot load
on 30 GB of VRAM; the patched build asks for 6.7 GiB, and 3.7 GiB at a 256-token
micro-batch.

Why it is published as a patch: the license permits redistribution of modified
sources, but a diff against a pinned revision keeps the change reviewable and
keeps this repository from carrying a copy of the whole engine. The patch is
authored upstream, so no notice is removed and no authorship is claimed here.

To reconstruct the full tree:

```bash
git clone https://github.com/ggml-org/llama.cpp src/llama.cpp
cd src/llama.cpp
git checkout --detach 8d60873dfb8619f2b5ed31adfbab07cccb40db5c
git apply ../patches/inkling2-mask-chunks-32752.patch
```

`setup/build-llama.sh` performs those steps, checks the patch hash first, and is
safe to re-run. The patch can be dropped once the pull request merges upstream.

## Unmodified upstream: model weights

| Component | Project | Revision | Licence |
| --- | --- | --- | --- |
| Swift 1.5 Qwen3.8-27B | [ukisai/Swift-1.5-Qwen3.8-27B-GGUF](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27B-GGUF) | `a1614465cfa35d04d3e8575d713fa779662b5eab` | as stated on the model card |
| Gemma-4-31B QAT Q4_0 | [llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF](https://huggingface.co/llmfan46/gemma-4-31B-it-qat-q4_0-uncensored-heretic-GGUF) | `053a14eaa2fb22e77f139d1adc5cb31960348765` | Apache-2.0 |
| Gemma chat template | [google/gemma-4-31B-it](https://huggingface.co/google/gemma-4-31B-it) | `842da3794eaa0b77d5f08bae87a17459d91ff475` | as stated on the model card |
| Inkling-2-Mini (GGUF) | [unsloth/Inkling-2-Mini-GGUF](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF) | `45fd08764f2b0bf16b03a5483a80e5c7aaec8772` | Apache-2.0 |
| Inkling-2-Mini (source) | [thinkingmachines/Inkling-2-Mini](https://huggingface.co/thinkingmachines/Inkling-2-Mini) | upstream of the GGUF conversion | Apache-2.0 |
| Sakura Qwen Image 2.1 Turbo | [webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF](https://huggingface.co/webmp3/Sakura-Qwen-Image-2.1-Turbo-Uncensored-GGUF) | `583e2bf9` at download time; the hub history has since moved | Qwen Research Licence |
| Qwen-Image-2.1-Turbo | [Qwen/Qwen-Image-2.1-Turbo](https://huggingface.co/Qwen/Qwen-Image-2.1-Turbo) | base model | Qwen Research Licence |

Only the Inkling GGUF under `Mainline_Support/` carries the tensor layout that
mainline llama.cpp reads; `setup/download-models.sh` fetches that file and renames
it. The same repository also ships a drafter file that this recipe does not use:
its tokenizer vocabulary does not match what the engine expects.

## Unmodified upstream: runtimes and services

| Component | Version | Licence | Where |
| --- | --- | --- | --- |
| ComfyUI | 0.37.0, `73c9bad4` | GPL-3.0 | <https://github.com/Comfy-Org/ComfyUI> |
| ComfyUI-GGUF | `373048b8` | Apache-2.0 | <https://github.com/leejet/ComfyUI-GGUF> |
| SearXNG | 2026.9.25 | AGPL-3.0 | `ghcr.io/searxng/searxng` |
| Crawl4AI | 0.9.4 | Apache-2.0 | `docker.io/unclecode/crawl4ai` |
| PyTorch | 2.13.0+cu130 | BSD-3-Clause | <https://pytorch.org> |
| CUDA toolkit | 13.2 | NVIDIA toolkit licence | <https://developer.nvidia.com/cuda-toolkit> |
| NVIDIA driver | 620.70.06, open module | NVIDIA licence | <https://www.nvidia.com> |

## Clients, not distributed

DSH and Pi are used as clients against the router's OpenAI-compatible endpoint.
Neither is redistributed, and neither is required: any client that accepts a base
URL and a model id works. The templates under `setup/clients/` are configuration
examples written here, not upstream files.

## Removed from an earlier version of this record

Ollama was part of the recorded deployment and appeared in an earlier version of
this repository. It was removed from the machine: the service, the fallback
model, and the client route are gone. A reader following this recipe does not
need it, and no script here installs or calls it.
