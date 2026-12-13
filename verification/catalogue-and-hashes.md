# Catalogue and weight verification

What was checked for the two-profile release of this tree, the command that
produced each result, and what was not run. This record supersedes the model
figures in [`snapshot-2026-10-27.md`](snapshot-2026-10-27.md), which documents
the earlier catalogue that also carried a Gemma-4-31B profile; the machine and
environment facts in that record still apply.

## Router catalogue

The running router was asked what it serves:

```console
$ curl -sS http://127.0.0.1:8080/v1/models
swift-1.5-qwen3.8-27b-q4-k-s          unloaded
swift-1.5-qwen3.8-27b-q4-k-s-vision   unloaded
```

Exactly two ids, both unloaded. Qwen4 is not on this router; it is served by
Strata on `127.0.0.1:8090`.

## Weight integrity

The six entries were listed in `models/SHA256SUMS`, the format
`setup/download-models.sh` writes, and checked against the weights on disk:

```console
$ sha256sum -c SHA256SUMS
Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf: OK
mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf: OK
qwen4/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf: OK
qwen4/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf: OK
qwen4/mtp-Qwen4-35B-A3B-Q8_0.gguf: OK
mmproj-Qwen4-35B-A3B-F16.gguf: OK
```

All six match. The run took 1 m 37 s for about 55 GB of reads. The checksum list
and [`models/manifest.json`](../models/manifest.json) were compared field by
field: no file is missing from either, and no hash differs.

## Router preset rendering

`setup/router/install-router.sh` was run with `AI_HOME` pointing at a scratch
directory and `models/` symlinked to the weights, which is the closest check
available without re-downloading:

```console
$ AI_HOME=$(mktemp -d) bash setup/router/install-router.sh
wrote /tmp/…/runtime/models.ini
all referenced files exist
```

The rendered preset has three sections: the shared `[*]` block and the two
profiles. It contains no `chat-template-file` line, because neither profile sets
a chat template and each uses the template embedded in its own weights.

## Qwen4 context agreement

The clients and the engine now state the same number. `models/strata/qwen4-strata.json`
runs `--max-context 458752`, and both client catalogues list Qwen4 at 458,752
tokens under the label `448K`:

| Surface | Context |
| --- | --- |
| `qwen4-strata.json` `--max-context` | 458,752 |
| DSH profile, strata provider | 458,752 |
| Pi `models.json`, strata provider | 458,752 |

## Not run

- A clean-machine execution of the whole recipe. The checks above ran against
  the recorded weights and build, not from an empty machine.
- `setup/verify.sh` and `setup/verify.sh --load`. They need a full `AI_HOME`
  install, so neither was executed for this record.
- The downloads themselves. No file was fetched from Hugging Face during this
  verification; the hashes were checked against weights already on disk.
- The Podman web stack, ComfyUI, and the image workflows.
- Any answer-quality benchmark, and any long-context session.
