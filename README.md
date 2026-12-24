# TokenTach

**A tachometer for your local AI.** TokenTach is a small Mac menu bar app that shows how fast your local inference server is running: live tokens per second, prompt-reading speed, requests in flight, cache hits and memory. It works with Splash, LM Studio, Ollama, llama.cpp and vLLM, and finds whichever one you're running.

<img src="docs/dashboard.png" alt="TokenTach dashboard: 98.5 tokens per second live from Splash, with gauges for prompt reading, 5-minute average output, first-token time, prompt cache hits and memory" width="380">

![App and menu bar icons](docs/icons.png)

## What it shows

- **Menu bar:** live output speed (for example `110.4 t/s`) while a request is generating, `idle` between requests, `offline` if no server answers. Hover for a summary; click for details, the dashboard and pause.
- **Dashboard window:** big live speed, a sparkline of recent throughput, prompt-reading speed, 5-minute average, requests done, tokens out, time to first token, prompt-cache hit rate, memory, thermal state and loaded models. Speeds, first-token time, cache hits and memory show as tach dials with a red zone; rate dials auto-range to the next round number above the session peak. Running counts show as odometers.

## Supported servers

| Server | Default port | What TokenTach reads | Live speed |
|---|---|---|---|
| Splash | 8000 | `/metrics` (Prometheus) and `/v1/models` | Yes, every 2 s |
| vLLM | 8000 | `/metrics` and `/v1/models` | Yes |
| llama.cpp server | 8080 | `/metrics` (start with `--metrics`) and `/v1/models` | Yes |
| LM Studio | 1234 | `/api/v0/models` and `lms log stream` | Per finished request |
| Ollama | 11434 | `/api/ps` | No (models and memory only) |
| Any OpenAI-compatible server | any | `/v1/models` | No (models only) |

**Auto-detect** checks ports 8000, 1234, 11434, 8080 and 11234 and tells servers apart by their metric names (`splash_`, `vllm:`, `llamacpp:`) or their own endpoints. You can also pick a server and enter a custom address; the choice is remembered.

Live speed comes from the difference between two readings of the server's total-output-tokens counter, divided by the time between them, so it reflects real throughput across all requests, not a single request's average.

## Install

TokenTach comes two ways. Both show the same dashboard (`index.html`).

### Mac app (standalone)

Needs macOS 12 or later. No Claude account or other software needed.

1. Download `TokenTach.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **TokenTach.app** to Applications and open it.

Releases from 1.0.1 on are signed with a Developer ID and notarized by Apple, so they open with no security prompt. (Version 1.0.0 wasn't signed: if you have it, replace it with the latest release.)

TokenTach starts monitoring right away and puts its speed in the menu bar. Closing the window keeps it running in the menu bar (it shows in the Dock only while the window is open). Quit from the menu bar item.

**Build it yourself** instead (your own build gets an ad-hoc signature, which runs on the Mac that built it). Needs Xcode or the Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/super-jae/tokentach && cd tokentach
scripts/build-app.sh
open dist/TokenTach.app
```

For development, `swift run --package-path mac` runs it straight from the repo.

### Claude desktop app

TokenTach is also a Claude artifact with the `desktop` capability. Open it in the Claude desktop app, choose **Install as app**, click **Start monitoring** and allow the two permissions it asks for: **Full access** (to run `curl` against your server and, for LM Studio, the `lms` command) and **Menu bar**. If an older install still shows the name "LM Meter" in the menu bar or Dock, remove it and install again: the installed name is fixed at install time.

## Security

- **Mac app:** the dashboard page can ask the app for exactly four things: a GET request to an `http://` or `https://` address (for `/metrics` and model lists), LM Studio's `lms log stream` with fixed arguments, the menu bar item, and the window. It never runs a shell, and it isn't sandboxed (it needs to start `lms`). Plain `http` is allowed only for local-network addresses.
- **Both:** server addresses you type must be plain `http://` or `https://` addresses with no user name or password. TokenTach only reads from servers; it never sends prompts or changes anything.
- TokenTach has no telemetry and makes no other network requests, apart from the dashboard's web fonts (it falls back to system fonts offline).

## Signing and releases

Every push builds the app on GitHub Actions (**Actions → Mac app**, download the `TokenTach` artifact). Publishing a GitHub release builds it again and attaches `TokenTach.zip` to that release. To make a new release, bump `VERSION`, push, then publish a release whose tag matches (for example `v1.0.2`).

When the repository has these secrets, every build is signed with the Developer ID, notarized and stapled, and the build checks that macOS's Gatekeeper accepts it. Without them (for example in a fork), builds get an ad-hoc signature instead:

| Secret | What |
|---|---|
| `MAC_CERT_P12_BASE64` | Your "Developer ID Application" certificate exported as .p12, base64-encoded |
| `MAC_CERT_PASSWORD` | The .p12 password |
| `NOTARY_APPLE_ID`, `NOTARY_APP_PASSWORD`, `NOTARY_TEAM_ID` | Apple ID, an app-specific password and your team ID, for `notarytool` |

## Tests

```bash
node tests/smoke.mjs
```

The smoke test pulls the metrics parser and the server adapters out of `index.html` and checks them against a real Splash `/metrics` sample (`tests/fixtures/splash.prom`), plus small vLLM and llama.cpp samples. It also checks the page's side of the Mac app's bridge (requests, menu bar items and clicks, LM Studio's stream). It needs Node 18 or later and nothing else.

## Not production yet

This is a local tool: each person runs it on their own Mac. Of the 13 production layers:

- **Has:** Frontend; Version Control (this repo); CI (GitHub Actions runs the smoke test and builds the Mac app on every push); code signing (Developer ID, notarized, checked by Gatekeeper in CI).
- **Partly:** APIs & Backend Logic (adapters for five servers; only Splash's format was checked against a live server, the vLLM and llama.cpp metric names are from their documentation); Error Tracking & Logs (a raw-data panel in the window, nothing persisted).
- **Missing:** Auth & Permissions (assumes servers on localhost without API keys; a server that needs a key won't answer); Security review (the Mac app's bridge is narrow and runs no shell, but the Claude artifact version still needs full access, and nobody outside has reviewed either); Testing beyond the smoke test (no tests of the UI, the Swift app or LM Studio's log parsing); Availability & Recovery (stops when the app quits; it does retry LM Studio's log stream).
- **Not applicable for a local app:** Database & Storage (only one saved setting), Hosting & Deployment, Cloud & Compute, Rate Limiting, Caching & CDN, Load Balancing & Scaling.

## License

MIT. See [LICENSE](LICENSE).
