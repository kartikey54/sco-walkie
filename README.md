# Walkie for SCO: ask the warehouse, out loud

[![build](https://github.com/kartikey54/sco-walkie/actions/workflows/build.yml/badge.svg)](https://github.com/kartikey54/sco-walkie/actions/workflows/build.yml)

**TL;DR** Walkie is a push-to-talk assistant for Sam, the CrunchCo warehouse manager, on InterSystems Supply Chain Orchestrator (SCO). Sam holds a button on his phone and asks *"which lot of candy canes do I pack next?"*, *"which supplier is late again?"*, *"will it be damp at the dock?"* or *"give me the morning briefing"*, and hears a short answer read from SCO data. It runs **entirely on your machine for free**: a local model through Ollama (no API key, no data leaves the box), **IRIS Vector Search** to understand what Sam means, and **IRIS Interoperability as the tracing system**: every question is one Interoperability session, so each answer has a full trace (Visual Trace, SQL, a cube, Business KPIs, IRIS BI dashboards) with prompts, tokens and timings. A grounding guard checks every number, lot and date the model says against the facts SCO returned; if anything is off, Sam hears the tool's own sentence instead. This implements Ideas Portal [DPI-I-689](https://ideas.intersystems.com/ideas/DPI-I-689), *Use InterSystems Interoperability as a traceability tool for GenAI LLM pipelines*. `docker compose up -d --build`, then open http://localhost:52790/walkie/index.html.

![Walkie: talk](docs/media/talk.png)

## Why Sam would use it on a Monday morning

Sam is on the floor, not at a desk. His hands are full and the answers he needs are small: one lot number, one supplier, one zone. Walkie gives him those in a sentence, in his words, and shows the numbers behind each answer on the screen.

| Sam says | Walkie answers from | Contest task |
|---|---|---|
| "Give me the morning briefing" | late store orders, orders due in 3 days, least reliable supplier, trucks running late, stock expiring within 21 days, damp zones in the next 48 h (the dashboard, spoken) | 4 Warehouse dashboard |
| "Which supplier is late most often?", "How reliable is the bakery?" | on-time delivery per supplier: delivered supply shipments vs committed arrival (8 h grace); in-transit trucks whose ETA is past the committed time | 1 Supplier KPI |
| "Which lot of candy canes should I pack next?" | first expiry first out over SCO inventory, skipping expired lots and lots that expire within 21 days, with the zone the lot is in and the lots it skipped | 2 Next-expiring lot API |
| "Will it be damp at the dock?" | hourly humidity forecast for the warehouse coordinates (Open-Meteo), modelled per zone; zones over their limit and the cookie, chocolate and snack lots stored there; SCO issues raised every hour | 3 Humidity alerts |
| "How many store orders are late?", "What's our best selling basket?", "How many candy canes do we have?" | late and due orders by customer, revenue by basket, stock on hand, usable stock and open purchase orders | 4 |
| "What do I do with a crushed case?" | the warehouse handbook (own dataset), found by Vector Search | |
| "Log this: dock door 3 seal is broken" | proposes an SCO issue with Sam's words; created after he taps Confirm | Issue Management |

Everything is computed **as of Friday 2026-12-11**, the contest snapshot date; the weather is live.

## Install and run (Docker, 3 commands)

Requirements: Docker with Compose v2, git, internet access during the build and the first start, about 5 GB of free memory (SCO about 2 GB, the local model about 2 GB). Works on x86-64 and ARM64 (Apple silicon). No GPU needed, no API key, no `sudo`.

```bash
git clone https://github.com/kartikey54/sco-walkie.git
cd sco-walkie
docker compose up -d --build
```

The build starts from `containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3`, installs IPM, then installs this module with IPM. The installer downloads the CrunchCo snapshot from [sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup) at a pinned commit (as the organizers asked) and loads it into the SCO data model, loads the Walkie dataset, downloads the sentence-embedding model (all-MiniLM-L6-v2, ONNX, pinned revision), builds the vector index, adds seven items to the SCO production, pulls the humidity forecast and raises humidity issues, builds six cubes, registers seven Business KPIs and two IRIS BI dashboards, and runs the unit tests. The first build takes about 5 minutes.

On the first start the `ollama-pull` service downloads the local model (**qwen3:1.7b**, about 1.4 GB) into a volume. Until it is there Walkie still answers every question, with the tools' own sentences; the status line on the page turns green when the model is ready (`docker compose logs -f ollama-pull` shows the download).

| What | URL |
|---|---|
| Walkie (phone page: talk, today, traces) | http://localhost:52790/walkie/index.html |
| Status (embedder, model, production) | http://localhost:52790/walkie/api/status |
| Next-lot API (task 2) | http://localhost:52790/walkie/api/lots/next?item=candy%20canes |
| IRIS BI dashboard: assistant traces | http://localhost:52790/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Walkie/Assistant%20traces.dashboard |
| IRIS BI dashboard: warehouse | http://localhost:52790/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Walkie/Warehouse.dashboard |
| Production (Visual Trace, settings) | http://localhost:52790/csp/sc/EnsPortal.ProductionConfig.zen?$NAMESPACE=SC |
| Management Portal | http://localhost:52790/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC |

The portal pages need SuperUser / SYS. Ports 52790 (web) and 1990 (superserver) are bound to 127.0.0.1, so Walkie can run next to another SCO container. Stop with `docker compose down`.

**Voice** works in Chrome, Edge and Safari (the browser's own speech recognition and speech synthesis; Firefox has no speech recognition, so type instead). Browsers allow the microphone on `localhost`; to use a phone on your network, open the page through HTTPS (for example a tunnel), since browsers block the microphone on plain-HTTP addresses other than localhost. Hold the button (or the space bar) and talk; release to send.

### Using a different model

Any model Ollama has, or any OpenAI-compatible endpoint:

```bash
WALKIE_LLM_MODEL=qwen3:4b docker compose up -d --build            # bigger, better wording, slower on CPU
WALKIE_LLM_URL=http://host.docker.internal:11434 docker compose up -d --build   # Ollama on the host (uses the Mac GPU)
```

Or change it while running: Management Portal, production, item **Walkie.LLM**: *Provider* (`ollama` or `openai`), *URL* (e.g. `https://api.openai.com/v1`), *Model*, and *Credentials* (an Interoperability credential whose password is the API key). The planner mode is on **Walkie.Agent**: `auto` (default), `model`, `router`, `offline`.

### Without Docker (IPM)

```
zpm "install sco-walkie"
```

on an SCO instance (namespace with the SCO data model). The installer does the same steps as above. For the ONNX embedding model install `onnxruntime` and `tokenizers` into the IRIS Python path (`python3 -m pip install --target <mgr>/python --no-deps -r python-requirements.txt`); without them Walkie uses a built-in hashing embedder (no download, weaker on paraphrases). Point **Walkie.LLM** at your Ollama or OpenAI-compatible endpoint.

## How it works

![Walkie: one trace](docs/media/traces.png)

```
 phone page (push to talk, speech synthesis)
     |  POST /walkie/api/ask
     v
 Walkie.Ask (business service) --- one Interoperability session per question ---------------------+
     v                                                                                            |
 Walkie.Agent (business process)                                                                  |
   1 -> Walkie.Retriever  IRIS Vector Search: VECTOR_COSINE over 216 passages (intents, products,  |
                          suppliers, customers, spoken aliases, handbook), MiniLM embeddings        |
                          computed in Embedded Python                                              |
   2    plan: the router (vector hits + keywords) when it is confident, else                       |
        -> Walkie.LLM     the model picks tool + arguments as JSON (schema-constrained); ids the    |
                          model invents are rejected and taken from Vector Search                   |
   3 -> Walkie.Tools      the tool runs SQL on SC_Data and returns facts + a plain sentence         |
   4 -> Walkie.LLM        the model words the answer for a phone speaker, from the facts only      |
   5 -> Walkie.Guard      every number, lot number, date and time in the answer must be in the      |
                          facts; otherwise Sam hears the tool's sentence (and the trace says why)   |
     v                                                                                            |
 Walkie_Data.Turn (one row per question: tool, plan/answer source, tokens, ms, grounded, thumbs) --+
```

* **Vector Search** does three jobs: it turns how Sam says things into SCO ids (*"the gingerbread men"* is PART004, *"the bakery"* is Golden Oven Bakery, SUP-0002), it finds the closest intent examples for the router, and it retrieves handbook passages. The same resolution works in the plain API: `/lots/next?item=candy canes`.
* **The local model is optional.** The router plus the tools' sentences answer every question with no model at all (planner `offline`); the model makes answers sound natural and handles phrasings the router is unsure of. Small local models do misread numbers sometimes; that is what the guard is for.
* **No third-party tracing service.** The trace is the Interoperability message store: each step is a request/response pair with its own message class (`Walkie.Msg.*`), so the Visual Trace shows the prompt, the reply, the model, the tokens and the milliseconds of each step. `GET /walkie/api/trace/{session}` returns the same spans as JSON, the **Traces** tab draws them as a waterfall, `Walkie_Data.Turn` and the `WalkieTurns` cube give the LLM-ops numbers (answer time, tokens, grounded share, Sam's thumbs), and two Business KPIs (`WalkieGroundedPct`, `WalkieAnswerSeconds`) put them next to the warehouse KPIs in SCO. Retention is the production's normal message purge.

Example: everything one question did, in SQL

```sql
SELECT h.ID, h.TimeCreated, h.SourceConfigName, h.TargetConfigName, h.MessageBodyClassName
FROM Ens.MessageHeader h WHERE h.SessionId = ? ORDER BY h.ID
```

```sql
SELECT Tool, COUNT(*) AS questions, AVG(TotalMs) AS avgMs, SUM(PromptTokens + CompletionTokens) AS tokens,
       SUM(CASE WHEN AnswerSource = 'model' THEN 1 ELSE 0 END) AS modelWorded
FROM Walkie_Data.Turn GROUP BY Tool
```

### SCO features used

| SCO / IRIS feature | Where |
|---|---|
| SCO data model (SC_Data) | every tool reads it; contest snapshot loaded into it |
| Analytics cubes | `WalkieSupplierDelivery`, `WalkieLotExpiry`, `WalkieSalesOrders`, `WalkieSalesLines`, `WalkieZoneHumidity`, `WalkieTurns` |
| Business KPIs | `WalkieSupplierOnTime` (task 1), `WalkieDampZoneHours` (task 3), `WalkieExpiringStockPct`, `WalkieLateStoreOrders`, `WalkieRevenue` (task 4), `WalkieGroundedPct`, `WalkieAnswerSeconds` (the assistant) |
| Issue Management | humidity issues per zone and day (task 3), floor reports Sam logs by voice |
| Data Integration / Interoperability | `Walkie.Weather` pulls the forecast every hour; the assistant itself is a production |
| Dashboard | the phone's **Today** tab ([screenshot](docs/media/today.png), [on a phone](docs/media/phone.png)), the spoken briefing, IRIS BI dashboards *Walkie/Warehouse* and *Walkie/Assistant traces* |
| IRIS REST API | `/walkie/api` (below) |
| IRIS Vector Search, Embedded Python | `Walkie.Data.Passage`, `python/walkie` |

### API

| Method and path | What |
|---|---|
| `POST /walkie/api/ask` `{"question": "...", "channel": "voice", "planner": ""}` | ask; returns the answer, tool, arguments, cards, sources, timings, session and Visual Trace link |
| `GET /walkie/api/lots/next?item=PART003&minDays=21` | task 2: next lot (item may be an id, a name, or a spoken name) |
| `GET /walkie/api/dashboard` | the morning briefing: figures, humidity table, open Walkie issues |
| `GET /walkie/api/traces?limit=30` | recent questions and LLM-ops totals |
| `GET /walkie/api/trace/{session}` | one trace: every step with request, response and milliseconds |
| `POST /walkie/api/feedback` `{"turnId": 1, "score": 1}` | Sam's thumbs up / down |
| `POST /walkie/api/issue` `{"note": "...", "turnId": 1}` | create the confirmed floor report in SCO |
| `GET /walkie/api/issues`, `POST /walkie/api/humidity/refresh`, `GET /walkie/api/status` | |

Every POST needs the header `X-Walkie: 1` (the page sends it), so a plain cross-site form cannot drive the API.

## How good is it? (60 questions)

`data/walkie/eval/questions.csv` holds 60 questions in Sam's words (none of them are the intent examples in the index), with the expected tool and entity. `python3 scripts/eval.py` sends each through the API in three planner modes. Results with the default qwen3:1.7b, Ollama on an Apple M1 host (Metal); with Ollama in Docker on a laptop CPU, expect answers to take a few seconds longer:

| Planner mode | Right tool | Right entity | Model worded the answer | Model answer replaced by the guard | Median / p90 seconds |
|---|---|---|---|---|---|
| `offline` (router and tools only, no model) | 59/60 | 23/23 | 0/60 | n/a | under 0.1 / 0.1 |
| `auto` (default: model plans only when the router is unsure, 4 of 60) | 57/60 | 23/23 | 53/60 | 1 | 4.9 / 7.9 |
| `model` (model plans every question) | 50/60 | 20/23 | 54/60 | 1 | 6.5 / 10.2 |

(The 6 "log this" questions never go to the model: Sam confirms the issue on screen.) Two things stand out: a 1.7B model plans worse than the router plus Vector Search, which is why `auto` asks it only when the router is unsure; and the model is good at the part people notice, turning facts into one spoken sentence, with the guard catching the rare misread number.

The questions were also used while tuning the router's keywords, so read the router numbers as "fits these phrasings", not as a held-out score. The grounding column is the point: an answer with a number that is not in SCO's data does not reach Sam.

## Tests

18 IRIS unit tests run in the Docker build (`zpm "sco-walkie test -only"`), against the loaded snapshot; a failed install or a failed test stops the build. They check: own dataset and vector index present, Vector Search resolves spoken names, intents and handbook passages, next lot follows first expiry first out and the 21-day rule for every part, the tools' supplier on-time rate and late-order count equal the cubes behind the Business KPIs, the briefing passes its own grounding check, a question through the production leaves a complete trace, a model that is down never leaves Sam without an answer, the guard rejects invented numbers and lots, a recorded storm raises the dock issue but not the chocolate bay. Run them again:

```bash
docker compose exec sco iris session IRIS -U SC '##class(%IPM.Main).Shell("sco-walkie test -only")'
```

The core (router, guard, embedder, model client) also has 19 plain-Python tests: `python3 -m unittest discover tests/python -v`. GitHub Actions (`.github/workflows/build.yml`) does a clean x86-64 build on every push: Python tests, the Docker build with the IRIS tests, then starts SCO and asks a question through the production.

## Own dataset

`data/walkie/`, all written for this app:

* `handbook.md`: the CrunchCo warehouse handbook, 19 sections (first expiry first out, short-dated lots, damp weather procedure, zone limits, supplier contacts, receiving, packing, substitutions, cut-off times, safety, ...)
* `intents.csv`: 75 example questions for the 10 tools
* `aliases.csv`: 71 spoken names for products, suppliers and customers
* `zones.csv`, `lotZones.csv`: 5 warehouse zones (draft factor, humidity limit) and the zone of every lot in the snapshot (`scripts/make_dataset.py`)
* `weather-fixture.csv`: 96 recorded hours of a December 2025 storm at the warehouse coordinates (Open-Meteo historical API), replayed when the live forecast cannot be fetched
* `eval/questions.csv`: the 60 evaluation questions

## Bonus Table

| Bonus Title | Proof | Added |
|---|---|---|
| Build Your Own Dataset | `data/walkie/` (above): handbook, intents, spoken aliases, zones and lot locations, recorded storm, 60 evaluation questions | + |
| Business Intelligence Visualization | | |
| Embedded Python | `src/python/walkie` run inside IRIS by `Walkie.Py`: ONNX sentence embeddings, router, model client, tools, grounding guard; `Walkie.Humidity.Ingest`, `Walkie.Setup.Loader` | + |
| Docker Container Usage | `Dockerfile`, `docker-compose.yml` (SCO, Web Gateway, Ollama); `docker compose up -d --build` | + |
| IPM Package Deployment | `module.xml`; `zpm "install sco-walkie"` | + |
| Online Demo | | |
| Implement an InterSystems Community Idea | [DPI-I-689 Use InterSystems Interoperability as a traceability tool for GenAI LLM pipelines](https://ideas.intersystems.com/ideas/DPI-I-689): the assistant is a production; every retrieval, model call, tool call and guard check is a traced message; trace API and waterfall, `WalkieTurns` cube, KPIs and IRIS BI dashboard | + |
| Find a Bug in Supply Chain Orchestrator | | |
| Complete the Survey | | |
| First Article on Developer Community | | |
| Second Article on Developer Community | | |
| Video | | |

## Limits, honestly

* The model runs on CPU in Docker by default, so the first answer after a start takes longer (the model loads) and later answers take a few seconds. Questions the router is confident about skip the model's planning call.
* Answers are as of the snapshot day (2026-12-11), except the humidity forecast, which is live.
* The page and API have no login (demo); the role behind them can read SC_Data and write only SCO issues and Walkie's own tables.
* Voice recognition is the browser's; on Chrome it uses the browser vendor's speech service. Typing works everywhere.

## Also by the author

Two other entries in this contest, with no shared code: [Monday Morning for SCO](https://openexchange.intersystems.com/package/Monday-Morning-for-SCO) (a one-screen desk for what already happened) and [Rush Ahead for SCO](https://openexchange.intersystems.com/package/Rush-Ahead-for-SCO) (plays the rush forward and prices each fix). Walkie is the hands-free one.

## Credits and license

MIT, see [LICENSE](LICENSE). Author: Kartikey Sharma. Contest dataset: [sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup) (MIT). Embedding model: [all-MiniLM-L6-v2](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2) (Apache-2.0). Local model: [Qwen3](https://ollama.com/library/qwen3) (Apache-2.0) via [Ollama](https://ollama.com) (MIT). Weather: [Open-Meteo](https://open-meteo.com) (CC BY 4.0).
