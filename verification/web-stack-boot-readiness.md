# Web stack boot readiness

## What was checked

Whether the two rootless web-stack user services can start after a cold boot and
still retrieve pages, and whether the readiness gate that now precedes
`podman run` behaves as intended.

## Failure observed

After one boot the search service answered but Crawl4AI returned
`ERR_TUNNEL_CONNECTION_FAILED` for every URL, and the same request sent straight
to the Crawl4AI endpoint failed, so the fault was local to its container. Journal
evidence from that boot:

| Event | Time |
| --- | --- |
| Boot | 11:57:16 |
| Container created | 11:57:25.73 |
| `pasta`: `Couldn't connect flow socket: Network is unreachable` | 11:57:26 |
| NIC carrier and DHCP lease | 11:57:28.2 |
| NetworkManager `CONNECTED_GLOBAL` | 11:57:28.71 |
| Permanent browser created | 11:57:29.08 |
| First fetch attempt, no successes | 13:21 |
| Service stopped and recreated | 13:27:43 |
| Fetches succeed again | 13:29 |

The container and its rootless network stack started about two seconds before the
interface had carrier. User-scope `network-online.target` does not wait for
connectivity, and the rootless network stack and the Crawl4AI browser read host
routing and DNS when they start, so the broken path persisted until the container
was recreated.

## Change

Both units now run the installed `wait-for-network` helper as `ExecStartPre`. The
helper waits up to 120 seconds for a host default route and DNS resolution,
exits 1 on timeout so systemd retries the unit, and `Restart=on-failure` covers
`ExecStartPre` failures. `install-web-stack.sh` copies the helper to
`$HOME/.config/local-ai/web-stack/wait-for-network` with mode 755 and checks that
`ip`, `getent`, and `timeout` are present. `setup/verify.sh` runs the helper as
part of its search-stack checks.

## Checks run

| Check | Result |
| --- | --- |
| `sh -n setup/web-stack/wait-for-network` | pass |
| `bash -n setup/web-stack/install-web-stack.sh` | pass |
| `bash -n setup/verify.sh` | pass |
| Helper on a live network | exit 0 in 0.027 s |
| Helper with a failing probe and a 2 second timeout | exit 1 after 2.009 s, with the timeout diagnostic |
| Helper with an invalid timeout | exit 2, with the usage diagnostic |
| `systemd-analyze verify --user` on both unit files | exit 0, no output |
| `git diff --check` | pass |
| Relative markdown links in `README.md` and `setup/README.md` | no broken links |
| Privacy scan of the changed files | no local paths, user name, host name, or credentials; long strings are pinned commit hashes and upstream documentation URLs |
| Boot after the change, recorded machine | gate exited 0 at 11:05:12; container created 11:05:12.47; browser created 11:05:17; NetworkManager reached `CONNECTED_GLOBAL` at 11:05:12.27; zero `pasta` route or DNS error lines |
| Search, static fetch, JavaScript fetch, two-URL crawl after that boot | all seven smoke checks pass |
| `web_fetch` of the Wikipedia Coffee article after that boot | rendered Markdown returned |

## Files

| Path | Change |
| --- | --- |
| `setup/web-stack/wait-for-network` | New readiness helper |
| `setup/web-stack/local-ai-crawl4ai.service` | Runs the helper before `podman run`; drops the inert `network-online.target` ordering |
| `setup/web-stack/local-ai-searxng.service` | Same |
| `setup/web-stack/install-web-stack.sh` | Installs the helper and checks its tools |
| `setup/verify.sh` | Exercises the helper |
| `README.md`, `setup/README.md` | Document the gate and the retry behaviour |

## Not tested

- The public installer was syntax-checked and its helper was exercised directly,
  but the script was not run end to end on a clean machine. The boot evidence
  above comes from the recorded machine's deployment, which pins image digests
  and uses absolute paths where this public copy uses tags and `%h`.
- A boot with no network at all was not run. The retry path rests on the helper's
  timeout exit and on systemd restarting a unit whose `ExecStartPre` fails.
- Changing the host network while the containers run can still leave `pasta` with
  stale DNS. The documented remedy is
  `systemctl --user restart local-ai-searxng local-ai-crawl4ai`.
