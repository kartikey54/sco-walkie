**Walkie: ask your warehouse out loud**

**Online demo:** https://sco-walkie.developer.iris-cloud.app/walkie/index.html (no login needed; the demo runs without the local LLM, so answers use the tools' own sentences)

Sam runs the CrunchCo warehouse. In December he doesn't have time to click through dashboards. He's got a phone in one hand and a box in the other.

So Walkie lets him hold a button and just ask:
- "Which lot of candy canes do I pack next?"
- "Which supplier is late again?"
- "Will it be damp at the dock?"
- "Give me the morning briefing."

He hears a short answer, pulled straight from Supply Chain Orchestrator.

**How it works**
- A small model running locally (through Ollama) works out what Sam is asking. No API keys, and nothing leaves the machine.
- IRIS Vector Search matches loose wording like "candy canes" or "the damp corner" to the right products and locations.
- Every question runs as one Interoperability session, so you can open Visual Trace and see exactly what happened: the prompt, which tools ran, tokens and timing. That's the Ideas Portal idea DPI-I-689, put to work.
- Before Walkie says anything, it checks every number, lot and date against what SCO actually returned. If the model gets something wrong, Sam hears the plain answer from the tool instead.

**Try it**
`docker compose up -d --build`, then open http://localhost:52790/walkie/index.html

[![build](https://github.com/kartikey54/sco-walkie/actions/workflows/build.yml/badge.svg)](https://github.com/kartikey54/sco-walkie/actions/workflows/build.yml)

![Walkie answering two questions](docs/media/talk.png)

## What Sam can ask

| Sam asks | What he gets back | Contest task |
|---|---|---|
| "Give me the morning briefing" | Late store orders, orders due in the next 3 days, the least reliable supplier, trucks running late, stock that expires within 21 days, and any zone that will be damp in the next 48 hours | 4, the dashboard (spoken) |
| "Which supplier is late most often?" or "How reliable is the bakery?" | On-time rate per supplier (arrived within 8 hours of the promised time), how late they usually are, and which trucks are late right now | 1, supplier KPI |
| "Which lot of candy canes do I pack next?" | The oldest lot that still has at least 21 days left, where it sits, and the older lots it skipped and why | 2, next lot |
| "Will it be damp at the dock?" | The live humidity forecast for the warehouse, worked out per zone, plus the cookie, chocolate and snack lots stored in any zone that goes over its limit. An SCO issue is raised every hour for each damp zone | 3, humidity alerts |
| "How many store orders are late?", "What's our best selling basket?", "How many candy canes do we have?" | Late orders by store, revenue by basket, stock on hand and on order | 4 |
| "What do I do with a crushed case?" | The answer from the warehouse handbook (written for this app) | |
| "Log this: the seal on dock door 3 is broken" | A draft SCO issue in Sam's words. It is only created when he taps Confirm | Issue Management |

The data is the contest snapshot, so "today" is Friday 2026-12-11. The weather is live.

## Install

You need Docker with Compose, git, an internet connection for the build and the first start, and about 5 GB of free memory. It runs on Intel/AMD and on Apple silicon. No GPU, no API key.

```bash
git clone https://github.com/kartikey54/sco-walkie.git
cd sco-walkie
docker compose up -d --build
```

The build takes about 5 minutes. It starts from the SCO Community Edition image and installs Walkie with IPM, which:
- downloads the CrunchCo data from the organizers' repository (pinned to one commit) and loads it into SCO
- loads Walkie's own data (handbook, zones, example questions)
- downloads a small text-matching model and indexes everything for Vector Search
- adds Walkie's seven parts to the SCO production
- fetches the weather and raises any humidity issues
- builds the cubes, KPIs and two IRIS BI dashboards
- runs the unit tests (if any fail, the build stops)

On the first start, Docker also downloads the local language model (qwen3:1.7b, about 1.4 GB). Until it arrives, Walkie still answers every question with the tool's own plain sentence. The status line at the top of the page turns green when the model is ready. `docker compose logs -f ollama-pull` shows the download.

| Open | Address |
|---|---|
| Walkie (Talk, Today and Traces tabs) | http://localhost:52790/walkie/index.html |
| Is everything up? | http://localhost:52790/walkie/api/status |
| Next-lot API (task 2) | http://localhost:52790/walkie/api/lots/next?item=candy%20canes |
| Dashboard of every question asked | http://localhost:52790/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Walkie/Assistant%20traces.dashboard |
| Warehouse dashboard | http://localhost:52790/csp/sc/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Walkie/Warehouse.dashboard |
| The production (Visual Trace, settings) | http://localhost:52790/csp/sc/EnsPortal.ProductionConfig.zen?$NAMESPACE=SC |
| Management Portal | http://localhost:52790/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC |

Portal pages log in as SuperUser / SYS. Walkie uses ports 52790 and 1990 on 127.0.0.1 only, so it can run next to another SCO container. Stop it with `docker compose down`.

**Talking to it.** Voice works in Chrome, Edge and Safari, which have speech recognition built in (in Firefox, type instead). Hold the big button or the space bar, talk, and let go. Browsers only allow the microphone on `localhost` or HTTPS, so to use a real phone, open the page through an HTTPS tunnel.

### Want a bigger model, or a hosted one?

```bash
WALKIE_LLM_MODEL=qwen3:4b docker compose up -d --build                          # better wording, slower on a CPU
WALKIE_LLM_URL=http://host.docker.internal:11434 docker compose up -d --build   # use Ollama on your own machine (and its GPU)
```

You can also change it while Walkie runs: in the production, open the **Walkie.LLM** item and set Provider (`ollama` or `openai`), URL, Model and, for a hosted service, Credentials holding the API key. On **Walkie.Agent**, the Planner setting picks how much the model is used: `auto` (default), `model`, `router` or `offline` (no model at all).

### Without Docker

```
zpm "install sco-walkie"
```

in a namespace that has SCO. For the better text-matching model, also install two Python packages into IRIS: `python3 -m pip install --target <mgr>/python --no-deps -r python-requirements.txt`. Without them Walkie falls back to a simpler built-in matcher that needs no download. Then point **Walkie.LLM** at your Ollama or hosted model.

## How a question gets answered

![One question, step by step](docs/media/traces.png)

```
 phone page (hold to talk, answers read aloud)
     |
 Walkie.Ask            starts one Interoperability session for the question
     |
 Walkie.Agent          runs the steps below, in order
   1 Walkie.Retriever  Vector Search: which products, suppliers, stores, question types
                       and handbook passages are closest to what Sam said
   2 (plan)            simple scoring picks the tool; only when it's unsure does
     Walkie.LLM        the model pick (it can only choose real tools and real SCO ids)
   3 Walkie.Tools      the tool reads SCO's data and returns the facts and a plain sentence
   4 Walkie.LLM        the model rewords the facts as one or two spoken sentences
   5 Walkie.Guard      every number, lot and date it said must be in the facts,
                       otherwise Sam hears the tool's plain sentence
     |
 one summary row per question (tool, who answered, tokens, time, passed the check, thumbs up/down)
```

A few things worth knowing:
- **Vector Search does the "what did he mean" part.** "The gingerbread men" is product PART004, "the bakery" is Golden Oven Bakery. The same matching works in the plain API, so `/lots/next?item=candy canes` works.
- **The model is optional.** With the planner set to `offline`, Walkie answers everything from the tools alone. The model makes answers sound natural and helps with odd phrasings. Small models sometimes misread a number, and that's what the check in step 5 is for.
- **The trace is just the production's message log.** Each step is a request and a response, so Visual Trace shows the prompt, the reply, the model, the tokens and the time for every step. The **Traces** tab on the page shows the same steps as a timeline. The summary rows feed a cube, two SCO KPIs (share of answers that passed the check, average answer time) and the "Assistant traces" dashboard. There's no separate tracing service to run, and old traces are cleared by the normal message purge.

Everything one question did, in SQL:

```sql
SELECT h.ID, h.TimeCreated, h.SourceConfigName, h.TargetConfigName, h.MessageBodyClassName
FROM Ens.MessageHeader h WHERE h.SessionId = ? ORDER BY h.ID
```

Questions, time and tokens per tool:

```sql
SELECT Tool, COUNT(*) AS questions, AVG(TotalMs) AS avgMs, SUM(PromptTokens + CompletionTokens) AS tokens
FROM Walkie_Data.Turn GROUP BY Tool
```

### Which SCO and IRIS features it uses

| Feature | Used for |
|---|---|
| SCO data model | every answer reads it |
| Analytics cubes | supplier deliveries, stock by expiry, store orders, revenue, zone humidity, and the questions themselves |
| Business KPIs | supplier on-time (task 1), damp zone-hours (task 3), stock expiring, late store orders, revenue (task 4), plus answers that passed the check and average answer time |
| Issue Management | humidity issues per zone and day (task 3), and problems Sam logs by voice |
| Interoperability | the hourly weather pull, and the assistant itself |
| Dashboard | the **Today** tab ([screenshot](docs/media/today.png), [on a phone](docs/media/phone.png)), the spoken briefing, two IRIS BI dashboards |
| REST API, Vector Search, Embedded Python | the page's API, the matching, and all the Python logic |

### API

| Call | What it does |
|---|---|
| `POST /walkie/api/ask` with `{"question": "..."}` | ask a question; returns the answer, the facts behind it and a link to its trace |
| `GET /walkie/api/lots/next?item=PART003&minDays=21` | task 2: next lot (the item can be an id, a name, or how Sam says it) |
| `GET /walkie/api/dashboard` | the morning briefing figures and open Walkie issues |
| `GET /walkie/api/traces` and `GET /walkie/api/trace/{session}` | recent questions, and every step of one of them |
| `POST /walkie/api/feedback` with `{"turnId": 1, "score": 1}` | thumbs up or down |
| `POST /walkie/api/issue` with `{"note": "...", "turnId": 1}` | create the issue Sam confirmed |
| `GET /walkie/api/status`, `GET /walkie/api/issues`, `POST /walkie/api/humidity/refresh` | |

Every POST needs the header `X-Walkie: 1` (the page sends it), so another website can't trigger it.

## How well does it work?

I wrote 60 questions the way Sam might say them (none of them are the example questions in the index) and ran each one through the API three ways (`python3 scripts/eval.py`). Model: qwen3:1.7b through Ollama on an Apple M1. In Docker on a laptop CPU, expect each answer to take a few seconds longer.

| Mode | Right tool | Right product, supplier or store | Answer worded by the model | Model answers thrown out by the check | Typical / slow answer (s) |
|---|---|---|---|---|---|
| `offline`, no model | 59/60 | 23/23 | 0/60 | n/a | under 0.1 / 0.1 |
| `auto` (default; the model plans only when the scoring is unsure, 4 of 60 here) | 57/60 | 23/23 | 53/60 | 1 | 4.9 / 7.9 |
| `model`, the model plans everything | 50/60 | 20/23 | 54/60 | 1 | 6.5 / 10.2 |

The 6 "log this" questions never go to the model, because Sam confirms those on screen. What this shows: a 1.7B model is worse at picking the tool than simple scoring plus Vector Search, so the default only asks it when the scoring is unsure. Where it helps is turning facts into a sentence that sounds natural, and the check catches the rare wrong number. I also used these questions while tuning the scoring, so treat the first row as "works for these phrasings", not as a blind test.

## Tests

18 IRIS unit tests run during the Docker build, on the real snapshot. They check that the data and the index are there, that spoken names find the right products, that the next lot is always the oldest one with 21+ days left, that the supplier and late-order numbers match the cubes behind the KPIs, that a question leaves a full trace, that Sam still gets an answer when the model is down, that the check rejects made-up numbers and lots, and that a recorded storm raises a dock issue but not one for the dry chocolate aisle. Run them again with:

```bash
docker compose exec sco iris session IRIS -U SC '##class(%IPM.Main).Shell("sco-walkie test -only")'
```

There are also 19 plain-Python tests (`python3 -m unittest discover tests/python -v`). GitHub Actions does a clean build on every push: the Python tests, the Docker build with the IRIS tests, then it starts SCO and asks a question.

## Own dataset

All in `data/walkie/`, written for this app:
- `handbook.md`: a 19-section warehouse handbook for CrunchCo (oldest stock first, short-dated lots, damp weather, zone limits, who to call at each supplier, receiving, packing, swaps, truck times, safety)
- `intents.csv`: 75 example questions, spread over the 10 things Walkie can do
- `aliases.csv`: 71 everyday names for products, suppliers and stores
- `zones.csv`, `lotZones.csv`: 5 warehouse zones (how drafty each is, its humidity limit) and which zone every lot sits in
- `weather-fixture.csv`: 96 hours of a real December 2025 storm at the warehouse (Open-Meteo history), replayed if the live forecast can't be fetched
- `eval/questions.csv`: the 60 test questions above

## Bonus Table

| Bonus Title | Proof | Added |
|---|---|---|
| Build Your Own Dataset | `data/walkie/` (above) | + |
| Business Intelligence Visualization | | |
| Embedded Python | `src/python/walkie`, run inside IRIS by `Walkie.Py`: text matching, scoring, model calls, tools, the answer check; also the weather and data loading | + |
| Docker Container Usage | `Dockerfile`, `docker-compose.yml` (SCO, Web Gateway, Ollama) | + |
| IPM Package Deployment | `module.xml`; `zpm "install sco-walkie"` | + |
| Online Demo | https://sco-walkie.developer.iris-cloud.app/walkie/index.html (no login needed; the demo runs without the local LLM, so answers use the tools' own sentences) | + |
| Implement an InterSystems Community Idea | [DPI-I-689: use InterSystems Interoperability as a traceability tool for GenAI LLM pipelines](https://ideas.intersystems.com/ideas/DPI-I-689). The assistant is a production, so every lookup, model call, tool run and check is a traced message, with a trace API, a timeline view, a cube, KPIs and a dashboard | + |
| Find a Bug in Supply Chain Orchestrator | | |
| Complete the Survey | Completed 2026-12-17 ([contest survey](https://forms.cloud.microsoft/r/AGuRKF5Jpn)), signed as Kartikey Sharma for all three of my entries | + |
| First Article on Developer Community | | |
| Second Article on Developer Community | | |
| Video | | |

## Limits

- In Docker the model runs on the CPU, so the first answer after a start is slow (the model is loading) and later ones take a few seconds.
- Answers use the snapshot day (2026-12-11), except the weather, which is live.
- The page and API have no login, because it's a demo. Through SQL they can only read SCO data and write SCO issues and Walkie's own tables.
- Speech recognition is the browser's own. Typing always works.

## Also by me

Two other entries in this contest, sharing no code: [Monday Morning for SCO](https://openexchange.intersystems.com/package/Monday-Morning-for-SCO) (one screen for what already happened) and [Rush Ahead for SCO](https://openexchange.intersystems.com/package/Rush-Ahead-for-SCO) (plays the rush forward and prices each fix). Walkie is the hands-free one.

## Credits and license

MIT, see [LICENSE](LICENSE). Author: Kartikey Sharma. Contest data: [sc-developer-contest-setup](https://github.com/isc-chlangle/sc-developer-contest-setup) (MIT). Text-matching model: [all-MiniLM-L6-v2](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2) (Apache-2.0). Language model: [Qwen3](https://ollama.com/library/qwen3) (Apache-2.0) through [Ollama](https://ollama.com) (MIT). Weather: [Open-Meteo](https://open-meteo.com) (CC BY 4.0).
