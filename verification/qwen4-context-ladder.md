# How far the Qwen4 profile goes, and how the two engines compare

Two questions: how many tokens of context Qwen4-35B-A3B holds on this machine, and
which engine should serve it. Answer quality is not measured here.

## Configuration measured

| Item | Value |
|---|---|
| Weights | UD-IQ4_XS, two shards, 20.52 GB of weights plus an 11.52 GB engram table |
| Primary engine | Strata `qwen4-opt` fork, commit `a8f45982`, geometry `q4_lite` |
| Primary settings | int8 KV, MTP `--spec 4`, engram table in system RAM |
| Standby engine | llama.cpp `a274a3948`, `q8_0` caches, 128K |
| Hardware | RTX 4080 16 GB (display) and RTX 5060 Ti 16 GB, PCIe, no NVLink |

## Context ladder on Strata

Each rung restarted the engine at that maximum context, sent a prompt sized to the
window, then two follow-up turns. Acceptance required 1,024 MiB free on the first
card and 256 MiB on the second throughout.

| Context | Prompt tokens | Prefill | Decode | MTP accepted | Free VRAM (4080 / 5060 Ti) |
|---:|---:|---:|---:|---|---|
| 200,704 | 197,670 | 3,484 tok/s | 66.6 tok/s | 30/35 | 1,124 / 9,052 MiB |
| 262,144 | 259,104 | 3,300 tok/s | 61.1 tok/s | 31/39 | 1,115 / 8,922 MiB |
| 327,680 | 324,642 | 4,728 tok/s | 70.2 tok/s | 31/41 | 1,097 / 5,370 MiB |
| 393,216 | 390,180 | 4,501 tok/s | 57.7 tok/s | 27/41 | 1,155 / 5,060 MiB |
| 458,752 | 455,718 | 4,649 tok/s | 66.7 tok/s | 30/47 | 1,153 / 2,280 MiB |
| **524,288** | **521,256** | **4,561 tok/s** | **66.7 tok/s** | 24/44 | **1,165 / 1,890 MiB** |

Every rung passed. A full 512K window is ingested in 115 seconds. The model's
native limit is 1,048,576; the search stopped at 524,288, where the second card
still had 1.9 GB free, so a higher ceiling is plausible but untested.

## Engine comparison

The same 2,565-token prompt through both engines:

| Engine | Prefill | Decode | Context that holds |
|---|---:|---:|---|
| Strata | 1,329 tok/s | 83.6 tok/s | 524,288 with 1.9 GB spare |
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

- Context above 524,288 on Strata, and above 262,144 on llama.cpp.
- Answer quality, perplexity, or retrieval accuracy at depth.
- Runs longer than a 521K-token prefill plus follow-ups, roughly four minutes of
  continuous work.
