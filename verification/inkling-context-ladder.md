# How much context the Inkling profile holds

This record covers one question: how many tokens of context fit on this machine
before the memory reserves break, and what that costs in speed. It does not cover
answer quality at depth, which was not measured.

## Method

Each rung started the engine directly, with no router and no local tooling:

```bash
build/bin/llama-server -m models/Inkling-2-Mini-UD-IQ4_XS.gguf \
  -c <rung> -b 1024 -ub 256 -ctk q8_0 -ctv q8_0 \
  -ngl 99 -fa on -ts 10,38 -np 1 --jinja \
  --no-warmup -ot token_embd.weight=CUDA0
```

A rung passed only if all of these held:

1. The server loaded and `/health` answered.
2. At least 1,024 MiB stayed free on the RTX 4080 and 256 MiB on the RTX 5060 Ti.
3. A prompt of about `context - 2048` tokens, sized exactly with the model's own
   tokenizer, was ingested without an allocation error.
4. Three sequential turns over the full window returned replies.
5. No Xid, no device loss, no temperature above 80 °C, and no 5060 Ti clock above
   2,150 MHz.

Cheap load probes ran first because a failure there costs 30 seconds instead of
half an hour. The highest loadable rung then had to survive a real prefill.

## Ladder

| Context | Load result | Free VRAM, 4080 / 5060 Ti | Outcome |
| ---: | --- | ---: | --- |
| 262,144 | out of memory | — | rejected |
| 245,760 | out of memory | — | rejected |
| 229,376 | out of memory at `10,38`; 118 MiB free at `ub 192` | — | rejected |
| 221,184 | loaded, reserve breach | 655 / 594 MiB | rejected |
| 212,992 | out of memory at `10,38`; 853 / 860 MiB at `11,37` | — | rejected |
| 200,704 | loaded, reserve breach | 2,028 / 244 MiB | rejected |
| **196,608** | **loaded** | **1,510 / 386 MiB with projector** | **passed** |
| 180,224 | loaded | 1,802 / 952 MiB | passed |

The second card sets the ceiling: at high context its compute buffer reaches
4.8 GiB and fails first, which is why the split is `10,38` rather than `1,3`.

## Full-window runs

| Context | Prompt tokens | Prefill | Decode | Verdict |
| ---: | ---: | ---: | ---: | --- |
| 180,224 | 178,214 | 1,532.8 s (116.5 tok/s at depth) | 14.8 tok/s | passed |
| 196,608 | 194,613 | 1,751.0 s (111.3 tok/s at depth) | 13.7 tok/s | passed |

Prefill starts near 237 tok/s and decays to about 120 tok/s at the end of the
window, so the average cost of a full window is roughly half an hour. Decode at
16,384 tokens of context measured 21 tok/s on the same weights, so depth costs
about a third of the decode rate. CUDA graphs measured 21.5 to 22.5 tok/s against
20.1 to 21.4 without, a gain of about 5%, and stay disabled to match the rest of
the catalogue.

## Vision

With `--mmproj models/mmproj-Inkling-2-Mini-F16.gguf --mmproj-device CUDA0` at
196,608 tokens, an image turn worked: asked to describe a screenshot of an
installer window, the model named the window title correctly and used 1,306
prompt tokens including the image. A Q8_0 projector from the same model family
(345,910,944 bytes) was downloaded and not used; the F16 file is what the numbers
above were measured with.

## Speculative decoding

The model's own drafter (`dspark-Inkling-2-Mini-Q8_0.gguf`, 402,278,560 bytes)
does not load:

```
check_tensor_dims: tensor 'markov_w1.weight' has wrong shape;
expected 256, 200058, got 256, 201024
```

The file carries the padded vocabulary while the engine expects the unpadded one.
The profile therefore deploys with `spec-type = none`, the recipe does not fetch
the file, and the drafter remains unused until that mismatch is fixed upstream.

## Not measured

- **Answer quality at depth.** Nothing here says whether retrieval or reasoning
  stays accurate at 196,608 tokens. Only memory stability and speed were checked.
- **Other quants.** One 4-bit quant was tested. Smaller quants would free memory
  and probably allow more context; larger ones the opposite.
- **Other splits or micro-batches near the boundary.** `10,38` at `ub 256` was
  chosen after trying `1,3`, `9,39`, `10,38`, and `11,37`; the space between them
  was not swept.
- **Long-run stability.** The longest single run was 30 minutes of continuous
  prefill. Multi-hour sessions were not exercised.
