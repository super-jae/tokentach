# TokenTach

**A tachometer for your local AI.** TokenTach is a small Mac menu bar app that shows how fast your local inference server is running: live tokens per second, prompt-reading speed, requests in flight, cache hits and memory. It works with Splash, LM Studio, Ollama, llama.cpp and vLLM, and finds whichever one you're running.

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

TokenTach is a Claude artifact with the `desktop` capability, so it runs as a desktop app installed from the Claude desktop app.

1. Open the TokenTach artifact in the Claude desktop app and choose **Install as app** (or click the Install button on the page).
2. Open TokenTach and click **Start monitoring**.
3. Allow the two permissions it asks for:
   - **Full access**, so it can run `curl` against `localhost` and, for LM Studio, the `lms` command. The page itself can't reach `localhost` directly.
   - **Menu bar**, for the status item.

Permissions are asked again after each new version.

**Server addresses:** only `http://` and `https://` addresses are accepted. TokenTach passes them to `curl` with `--url` and `--proto =http,https`, so an address can't be read as a curl option or reach other schemes such as `file://`.

To work on it outside Claude, `index.html` is the whole app. It only runs its monitoring inside the installed desktop app, because it depends on the Claude desktop API (`claude.use("desktop")`).

## Tests

```bash
node tests/smoke.mjs
```

The smoke test pulls the metrics parser and the server adapters out of `index.html` and checks them against a real Splash `/metrics` sample (`tests/fixtures/splash.prom`), plus small vLLM and llama.cpp samples. It needs Node 18 or later and nothing else.

## Not production yet

This is a local tool for one person on one Mac. Of the 13 production layers:

- **Has:** Frontend; Version Control (this repo).
- **Partly:** APIs & Backend Logic (adapters for five servers; only Splash's format was checked against a live server, the vLLM and llama.cpp metric names are from their documentation); Error Tracking & Logs (a raw-data panel in the window, nothing persisted).
- **Missing:** Auth & Permissions (assumes servers on localhost without API keys; a server that needs a key won't answer); Security & RLS (full access lets the app run commands; fine for a personal tool, not something to hand out); Testing beyond the one smoke test (no tests of the UI, the tray or LM Studio's log parsing); CI/CD; Availability & Recovery (stops when the app quits; it does retry LM Studio's log stream).
- **Not applicable for a local app:** Database & Storage (only one saved setting), Hosting & Deployment, Cloud & Compute, Rate Limiting, Caching & CDN, Load Balancing & Scaling.
