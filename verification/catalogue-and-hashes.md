# Catalogue and weight verification

What was checked for the Q6_K release, the command that produced each result, and
what was not run. The Q4 458,752-token deployment is retired; this record replaces
its catalogue and hash figures.

## Router catalogue

```console
$ curl -sS http://127.0.0.1:8080/v1/models
swift-1.5-qwen3.8-27b-q4-k-s          unloaded
swift-1.5-qwen3.8-27b-q4-k-s-vision   unloaded
```

Exactly two ids, both unloaded. Qwen4 is not on this router; Strata serves it on
`127.0.0.1:8090`.

## Strata catalogue

```console
$ curl -sS http://127.0.0.1:8090/v1/models
qwen4-35b-a3b-q6k                      loaded
qwen4-35b-a3b-iq4-xs                   alias_of qwen4-35b-a3b-q6k
```

Both entries report a 131,072-token context. The `iq4-xs` name is kept only as a
compatibility alias for sessions started before the rename; it does not select a
different set of weights.

## Weight integrity

The six entries are written by `setup/download-models.sh` and recorded in
[`models/manifest.json`](../models/manifest.json):

```console
$ sha256sum -c SHA256SUMS
Swift-1.5-Qwen3.8-27B-Q4_K_S.gguf: OK
mmproj-Swift-1.5-Qwen3.8-27B-F16.gguf: OK
qwen4/Qwen4-35B-A3B-QUASAR-Q6_K-00001-of-00002.gguf: OK
qwen4/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf: OK
ultra/Qwen4-35B-A3B-PLE-Q8_0.gguf: OK
mmproj-Qwen4-35B-A3B-F16.gguf: OK
```

The Q6 main file is 30,612,132,128 bytes and SHA-256
`2f3ee12f698689d7e0c19a0292a0d03c29dbac47033e9c37b7afef570813314e`. The Q8 table
is 21,760,423,792 bytes and SHA-256
`d40e5a44c5859d1a9c215c219feb1108d212898f8f3b74565703e3147d7bbf56`.

## Context agreement

The clients and the engine state the same number:

| Surface | Context |
| --- | --- |
| `qwen4-q6km-128k.json` `--max-context` | 131,072 |
| DSH profile, strata provider | 131,072 |
| Pi `models.json`, strata provider | 131,072 |

## Not run

- A clean-machine execution of the whole recipe. The checks ran against the
  recorded weights and build, not from an empty machine.
- The downloads themselves. No file was fetched from Hugging Face during this
  verification; the hashes were checked against files already on disk.
- The Podman web stack, ComfyUI and the image workflows.
- Multi-hour sessions at the 128K limit.

The Q4 catalogue, its four-shard hash list and its 458,752-token client agreement
are historical. The Q4 files were removed on 13 December 2026.
