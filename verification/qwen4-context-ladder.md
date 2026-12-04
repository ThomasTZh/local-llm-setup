# How far the Qwen4 profile goes, and how the two engines compare

Two questions: how many tokens of context Qwen4-35B-A3B holds on this machine, and
which engine should serve it. Answer quality is not measured here.

## Configuration measured

| Item | Value |
|---|---|
| Weights | UD-Q4_K_M, two shards, 23.66 GB of weights plus an 11.52 GB engram table |
| Primary engine | Strata `qwen4-opt` fork, commit `a8f45982`, geometry `q4_lite` |
| Primary settings | int8 KV, MTP `--spec 4`, engram table in system RAM, `--prefill auto`, `--expert-cache auto` |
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
| 753,664 | 750,630 | 2,879 tok/s | 48.6 tok/s | 1,111 / 1,134 MiB |
| 786,432 | 783,408 | 2,844 tok/s | 32.3 tok/s | 180 / 1,130 MiB — failed |

**The deployment runs at 458,752**, chosen for this tuning target rather than for
maximum context. The highest rung that passes the reserve rules is 753,664; at
786,432 the display card is left with 180 MiB, below the 1,024 MiB reserve this
deployment keeps for the desktop, so that rung is rejected rather than tuned around.

## Tuning at 458,752

Three repeats per configuration (pooled across runs where a configuration was
measured twice), a fresh full-window prompt each time so the prefix cache cannot
shorten the prefill, and the reserve checked after every request.

| Configuration | Prefill | Decode | n | Outcome |
|---|---:|---:|---:|---|
| `--prefill auto` (8,192), `--expert-cache auto`, `--spec-min-p 0.35` | 4,138 tok/s | 81.1 tok/s | 9 | baseline, kept |
| `--prefill auto:16384` | 4,315 tok/s | 73.7 tok/s | 6 | +4.3% prefill, -9% decode: rejected |
| `--prefill auto:32768` | 4,310 tok/s | 63.4 tok/s | 3 | no gain over 16K, -22% decode: rejected |
| `--spec-min-p 0.5` | 4,376 tok/s | 83.5 tok/s | 3 | inside the noise band, acceptance unchanged: rejected |
| `--expert-cache 8192` | - | - | 1 | did not fit: 697 MiB left on the display card |
| learned `--expert-profile` | 4,269 tok/s | 83.1 tok/s | 6 | did not reproduce (106.1 then 82.2): rejected |

The expert cache in auto mode sized 6,800-6,940 of the 10,240 slots (66-68%) and grew
into the remaining headroom during use, so it is filling the VRAM available. Decode
medians for identical settings ranged 57.3-99.0 tok/s between runs; that spread is why
no configuration change was adopted on this hardware at these sample sizes.

An earlier pass with UD-IQ4_XS reached 524,288 and stopped there because that was
the planned ceiling; the same rules applied to UD-Q4_K_M reach 44% further. The
524,288 decode figure of 35.5 tok/s is an outlier on the same build that measured
64.5 tok/s at 589,824, so treat the decode column as a band of roughly 48-68 tok/s
rather than a trend.

## Why one engine

The same 2,565-token prompt through both engines: Strata prefilled at 1,329 tok/s and
decoded at 83.6 tok/s; llama.cpp prefilled at 2,553 tok/s and decoded at 54.9 tok/s.
llama.cpp is faster to fill and not far behind on decode, but it pushes the display
card under its reserve above 262,144 tokens, so it serves the other three profiles
and Qwen4 runs only on Strata.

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

- Context above 753,664 on Strata.
- Answer quality, perplexity, or retrieval accuracy at depth.
- Runs longer than a 750K-token prefill plus follow-ups, roughly four minutes of
  continuous work.
