# Qwen4 Q6_K at 128K on two GPUs

What was measured for the Q6_K deployment, the commands that produced it, and
what was not run. The older Q4 context ladder and its 458,752-token deployment
are retired; their files were removed and are not reproducible from this tree.

## Configuration measured

| Item | Value |
|---|---|
| Weights | QUASAR QAT Q6_K main shard, 30.61 GB; 0 expert bytes rounded during packing |
| Engram | Official Q8_0 table, 21.76 GB, read directly from NVMe |
| MTP | Unsloth 7 December Q8_0 head, built into `mtp-rt-new` with q4_0 experts |
| Engine | Strata `qwen4-opt` fork, commit `a8f45982`, geometry `q4_lite` |
| Context | 131,072 tokens, int8 KV, one slot |
| Split | manual K=22: 4080 layers 0-21, 5060 Ti layers 22-39 plus head and main stage |
| Hardware | RTX 4080 16 GB (display) and RTX 5060 Ti 16 GB, PCIe, no NVLink |

The Q6 main file is 30,612,132,128 bytes, SHA-256
`2f3ee12f698689d7e0c19a0292a0d03c29dbac47033e9c37b7afef570813314e`.
The Q8 table is 21,760,423,792 bytes, SHA-256
`d40e5a44c5859d1a9c215c219feb1108d212898f8f3b74565703e3147d7bbf56`.

## 128K measurement

One fresh 126,350-token prompt, 256 output tokens, temperature 0. Each row is a
separate server start. Free VRAM was read after the request.

| Split | Prefill | Decode | Wall | 4080 free | 5060 Ti free |
|---|---:|---:|---:|---:|---:|
| Automatic K=31 (4080 31, 5060 9) | 3,347 tok/s | 49.5 tok/s | 39.2 s | 1,055 MiB | 4,724 MiB |
| Manual K=24 (4080 24, 5060 16) | not run | not run | | 1,147 MiB | 2,286 MiB |
| Manual K=22 (4080 22, 5060 18) | 4,095 tok/s | 59.6 tok/s | 32.1 s | 1,149 MiB | 1,174 MiB |

The engine's automatic split prices the 4080 as twice as fast per layer and puts
only nine layers on the 5060 Ti. K=22 moves nine layers to the second card; the
first card then has more room for its session and expert cache. Both cards end
near 1.1 GiB free, and the measured result is faster than the automatic split.

Engine-attributed writes during the K=22 128K request: 0.0 MiB. The whole-disk
counter moved 16.5 MiB, from background system activity. The engine reads the Q8
table from NVMe; it does not write a KV checkpoint to disk.

## Quality suite

Eight tasks, three repeats each, run through a temporary DSH headless profile
against the same endpoint: four coding and four agentic tasks. Both Q6 and the
retired Q4 control pass all 24 valid runs, so the suite is saturated and does not
separate them. One task initially failed on both models because the fixture did
not contain the exact file hashes the checker required; the sheet was added and
the checker corrected. The fixed A3 passed 3/3 on both.

The external QUASAR protocol gives the Q6_K 0.0183 KLD and 96.36% top-1 against
Q4_K_M at 0.0387 KLD and 93.20%. That is the quality reason to run Q6; the local
suite cannot confirm it.

## Functional checks

- **Text and reasoning:** short turns returned content and separated reasoning.
- **Vision:** the CPU encoder loaded in 0.6 s and described a test image correctly.
- **MTP:** the runtime loaded and drafts were accepted; the request timings show
  the drafter active.
- **Aliases:** `/v1/models` lists `qwen4-35b-a3b-q6k` and the legacy
  `qwen4-35b-a3b-iq4-xs` as an alias of it.
- **Context agreement:** the server, DSH and Pi all state 131,072 tokens.

## Not run

- A clean-machine execution of the whole recipe.
- Answer quality on a private or held-out set beyond the saturated eight-task
  suite and the external QUASAR figures.
- Multi-hour sessions at the 128K limit.
- The optional Podman search/crawl stack and ComfyUI image generation; those are
  unchanged from the earlier release.

The Q4 458,752-token ladder, its A/B tuning and its engine comparison are
historical. The Q4 weights, PLE, trunk, pack and configs were removed on
13 December 2026, so that path cannot be rebuilt from this tree.
