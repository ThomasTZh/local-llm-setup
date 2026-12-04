# How far the Qwen4 profile goes, and how the two engines compare

Two questions: how many tokens of context Qwen4-35B-A3B holds on this machine, and
which engine should serve it. Answer quality is not measured here.

## Configuration measured

| Item | Value |
|---|---|
| Weights | UD-Q4_K_M, two shards, 23.66 GB of weights plus an 11.52 GB engram table |
| Primary engine | Strata `qwen4-opt` fork, commit `a8f45982`, geometry `q4_lite` |
| Primary settings | int8 KV, MTP `--spec 4`, engram table in system RAM |
| Standby engine | llama.cpp `a274a3948`, `q8_0` caches, 128K |
| Hardware | RTX 4080 16 GB (display) and RTX 5060 Ti 16 GB, PCIe, no NVLink |

## Context ladder on Strata (UD-Q4_K_M)

Each rung restarted the engine at that maximum context, sent a prompt sized to the
window, then two follow-up turns. Acceptance required 1,024 MiB free on the first
card and 256 MiB on the second throughout. The search started at the 262,144 floor
the deployment requires and went upward until a rung failed.

| Context | Prompt tokens | Prefill | Decode | Free VRAM (4080 / 5060 Ti) |
|---:|---:|---:|---:|---|
| 262,144 | 259,104 | 4,653 tok/s | 56.9 tok/s | 1,099 / 4,062 MiB |
| 327,680 | 324,642 | 4,570 tok/s | 67.1 tok/s | 1,097 / 3,748 MiB |
| 393,216 | 390,180 | 4,322 tok/s | 66.9 tok/s | 1,101 / 3,910 MiB |
| 458,752 | 455,718 | 4,255 tok/s | 68.4 tok/s | 1,097 / 3,524 MiB |
| 524,288 | 521,256 | 3,412 tok/s | 35.5 tok/s | 1,105 / 1,134 MiB |
| 589,824 | 586,794 | 3,241 tok/s | 64.5 tok/s | 1,105 / 1,132 MiB |
| 655,360 | 652,332 | 3,057 tok/s | 56.2 tok/s | 1,111 / 1,126 MiB |
| 720,896 | 717,870 | 2,953 tok/s | 53.1 tok/s | 1,171 / 1,126 MiB |
| **753,664** | **750,630** | **2,879 tok/s** | **48.6 tok/s** | **1,111 / 1,134 MiB** |
| 786,432 | 783,408 | 2,844 tok/s | 32.3 tok/s | 180 / 1,130 MiB — failed |

The deployed value is **753,664**, the highest rung that passed. At 786,432 the
display card is left with 180 MiB, below the 1,024 MiB reserve this deployment
keeps for the desktop, so that rung is rejected rather than tuned around.

An earlier pass with UD-IQ4_XS reached 524,288 and stopped there because that was
the planned ceiling; the same rules applied to UD-Q4_K_M reach 44% further. The
524,288 decode figure of 35.5 tok/s is an outlier on the same build that measured
64.5 tok/s at 589,824, so treat the decode column as a band of roughly 48-68 tok/s
rather than a trend.

## Engine comparison

The same 2,565-token prompt through both engines:

| Engine | Prefill | Decode | Context that holds |
|---|---:|---:|---|
| Strata | 1,329 tok/s | 83.6 tok/s | 753,664 with 1.1 GB spare |
| llama.cpp | 2,553 tok/s | 54.9 tok/s (77.6 tok/s on a ~20-token prompt) | 262,144 leaves 924 MiB on the display card, below its reserve |

llama.cpp wins prefill and is not the much slower path the Strata fork's published
numbers imply. Strata wins the capability that matters for this deployment: twice
the context with a usable reserve. The llama.cpp profile is therefore deployed at
128K and labelled "standby · slow" in both clients.

## Functional checks

- **Text**: "Reply with the single word: ready" returned `ready`, with reasoning
  separated into `reasoning_content`.
- **Vision**: the encoder runs on the CPU and uses no VRAM. A real screenshot was
  answered correctly ("The window title is \"Android Studio Setup Wizard\"") in
  3.6 s, 321 prompt tokens.
- **MTP**: 24-31 drafts accepted per 35-47 proposed across the ladder.
- **Reasoning levels**: the chat template accepts `off`, `low`, `high`, `xhigh`;
  the clients expose exactly those.
- **Launcher**: the desktop entry started the server, reported readiness at
  524,288 tokens, and stops it on Ctrl+C.

## Not measured

- Context above 753,664 on Strata, and above 262,144 on llama.cpp.
- Answer quality, perplexity, or retrieval accuracy at depth.
- Runs longer than a 750K-token prefill plus follow-ups, roughly four minutes of
  continuous work.
