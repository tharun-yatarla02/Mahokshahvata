# AI-Powered Stock Analysis & Momentum Investment Platform

An end-to-end demo combining a momentum ranking engine, LLM-based news
sentiment analysis, politician trade tracking, and a paper (simulated)
trading engine for stocks and options, behind a FastAPI backend that also
serves a multi-page web dashboard.

No real money is traded — every portfolio is simulated.

> **New to the project?** Start with [docs/HANDOFF.md](docs/HANDOFF.md):
> setup from a fresh clone, how the code fits together, gotchas, and where
> to pick up. Progress and open work: [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md).

> **Final presentation (Nov 20, 2026):** [presentation/index.html](presentation/index.html),
> 20 slides in one self-contained HTML file covering the problem, features, market data,
> autopilot, architecture, database, security, reliability, pipeline, monitoring, the
> milestone journey, problems we fixed, cost and next steps. Open it in a browser (← → to
> move, F for full screen, `#7` in the URL jumps to slide 7). With GitHub Pages on (Settings →
> Pages → branch `master`, folder `/ (root)`) it is at
> https://tharun-yatarla02.github.io/Mahokshahvata/presentation/

**Status (since Dec 13, 2026): switched off, nothing deleted.** The site is not online. The
code, the 20-slide deck (link above) and every cloud resource except the VM's public IP are
kept, and the data is backed up in Cloud Storage. It can be turned back on in about 15 minutes (below).

How it got here: Kubernetes (GKE) with Cloud SQL, a load balancer and autoscaling from
Milestone 5 to Dec 11 ([docs/deploy/MILESTONE5.md](docs/deploy/MILESTONE5.md),
[docs/deploy/MILESTONE6.md](docs/deploy/MILESTONE6.md)), then from Dec 11 to Dec 13 one free
e2-micro VM at https://34-122-164-209.sslip.io. Neither old address answers any more.

## Hosting: off (current), how to turn it back on

| | Off (current) | Free tier VM | Kubernetes, low-cost | Kubernetes, full (as presented) |
|---|---|---|---|---|
| Runs on | nothing | 1 × e2-micro VM (free) | 1–2 GKE nodes | 2–3 GKE nodes, 2–4 pods |
| Database | backups in the bucket; VM disk kept | PostgreSQL in Docker on the VM | Cloud SQL | Cloud SQL |
| HTTPS | – | Caddy + Let's Encrypt | Google load balancer | Google load balancer |
| About $/month | **~$2–3** | ~$6 (VM public IP ~$3.65) | ~$55–60 | ~$85 |

**What exists now, and what it costs:**

| Resource | State | $/month |
|---|---|---|
| VM `mahokshahvata` (e2-micro, us-central1-a) | stopped (TERMINATED); 30 GB disk with all data kept | $0 (free tier) |
| VM external IP | released (no IP attached) | $0 |
| GKE cluster `mahokshahvata` | 0 nodes, autoscaling off, no load balancer | $0 (free tier) |
| Cloud SQL `mahokshahvata-db` | stopped (activation policy NEVER), disk kept | ~$2–3 |
| Cloud Storage bucket, Secret Manager, Artifact Registry | kept | within free tiers (registry: cents) |
| GitHub Actions | tests every push; **deploy is skipped** while the repo variable `SITE_HOST` is unset | $0 |

Latest database backup: `gs://project-262a2026-879b-4b49-88e-app-data/backups/daily_2026-12-13.dump`
(taken just before the VM was stopped; the VM's own disk has the same data).

### Turning the site back on (free tier VM, about 15 minutes)

`P=project-262a2026-879b-4b49-88e`. Run from the repo root.

1. Give the VM a public address and start it (a new IP; the old one was released):
   ```bash
   gcloud compute addresses create mahokshahvata-ip --region us-central1 --project $P
   gcloud compute instances add-access-config mahokshahvata --zone us-central1-a --project $P \
     --access-config-name external-nat \
     --address $(gcloud compute addresses describe mahokshahvata-ip --region us-central1 --project $P --format='value(address)')
   gcloud compute instances start mahokshahvata --zone us-central1-a --project $P
   ```
   Skip the `addresses create` line and drop `--address …` to use a cheaper ephemeral IP
   that changes on every stop.
2. `./deploy/free_tier_setup.sh`. It reads the VM's IP, sets the site address to
   `<ip-with-dashes>.sslip.io` (for example `34-1-2-3.sslip.io`), starts db, app and Caddy,
   and prints the address. Caddy gets the HTTPS certificate within a minute.
3. Turn deploys back on: GitHub → Settings → Secrets and variables → Actions → Variables →
   `SITE_HOST` = that address (or `gh variable set SITE_HOST --body 34-1-2-3.sslip.io`).
4. Google sign-in: Firebase console (project `mahokshahvata`) → Authentication → Settings →
   Authorized domains → add the new address.
5. Update the live-site links in `presentation/index.html` and this README.

The data comes back with the VM (it lives on the VM's disk). To restore a bucket backup
instead, on the VM in `/opt/mahokshahvata` with `C` as in the day-to-day commands below:
`gcloud storage cp gs://…/backups/<file>.dump backups/`, then
`$C exec -T db pg_restore -U app -d mahokshahvata --clean --if-exists --no-owner < backups/<file>.dump`.

To switch it off again: `gcloud compute instances stop …`, then
`gcloud compute instances delete-access-config mahokshahvata --zone us-central1-a --access-config-name external-nat`,
`gcloud compute addresses delete mahokshahvata-ip --region us-central1` and
`gh variable delete SITE_HOST`. A reserved IP left unattached costs ~$7.30/month, double the attached price.

### How the free tier VM works (while it's on)

- **Containers** (`/opt/mahokshahvata` on the VM): `db` (postgres:16-alpine, data in
  `./pgdata`), `app` (the image tagged `live`) and `caddy` (certificates in `./caddy-data`).
  Only Caddy publishes ports (80, 443); the database is not reachable from outside.
- **Deploys:** the pipeline moves the image tag `live` to the new commit after the tests
  pass. A systemd timer on the VM runs [deploy/vm_update.sh](deploy/vm_update.sh) every
  2 minutes: it pulls `live` and restarts only the app container when the image changed
  (about a minute of downtime per deploy). If the health check fails, the pipeline moves
  `live` back to the previous commit. A deploy takes 3–8 minutes end to end.
- **Backups:** [deploy/vm_backup.sh](deploy/vm_backup.sh) runs daily at 08:00 UTC: a
  `pg_dump` kept 14 days on the VM and copied to `gs://project-262a2026-879b-4b49-88e-app-data/backups/`.
- **Firewall:** `mahokshahvata-web` allows 80/443 from anywhere; SSH (`mahokshahvata-ssh`)
  only from the team's IPs.

Day-to-day commands:

```bash
gcloud compute ssh mahokshahvata --zone us-central1-a --project $P
cd /opt/mahokshahvata; C="sudo docker compose -f docker-compose.yml -f docker-compose.free.yml"
$C ps                          # what's running
$C logs --tail 50 app          # app logs (JSON lines)
$C restart app                 # restart the app
sudo systemctl start mahokshahvata-backup.service   # back up now
$C exec db psql -U app -d mahokshahvata             # SQL prompt
```

### Switching back to Kubernetes (about 30 minutes)

1. Start Cloud SQL and wait for `RUNNABLE`:
   `gcloud sql instances patch mahokshahvata-db --activation-policy=ALWAYS --project $P`
2. Copy the current data into Cloud SQL (it still holds the Dec 11 data): start the VM
   (step 1 above), dump with `$C exec -T db pg_dump -U app -d mahokshahvata -Fc > now.dump`,
   then from the VM (it can reach Cloud SQL's private IP) restore with the app's password from
   Secret Manager: `pg_restore -h 10.27.48.3 -U app -d mahokshahvata --clean --if-exists --no-owner now.dump`.
3. Nodes, pods and the load balancer:
   ```bash
   gcloud container clusters update mahokshahvata --zone us-central1-a --project $P --node-pool pool-medium --enable-autoscaling --min-nodes 1 --max-nodes 2
   gcloud container clusters resize mahokshahvata --zone us-central1-a --project $P --node-pool pool-medium --num-nodes 1
   kubectl scale deployment/app --replicas=1
   kubectl apply -f k8s/ingress.yaml    # only this file; k8s/deployment.yaml still names app:v6
   ```
   The load balancer gets a new IP (34.8.137.93 is gone); the site is then
   `<ip-with-dashes>.sslip.io` once the managed certificate covers it.
4. Point the pipeline back at GKE: restore the `deploy` job of `.github/workflows/ci.yml`
   from commit `80bea70` (`git show 80bea70:.github/workflows/ci.yml`) and set the new address in it.
5. Stop the VM so only one copy of the app writes data, and update the links.

For the full or low-cost Kubernetes settings (pods, nodes, PDB, CPU request) see
`git show 80bea70:README.md`, section "Turning it up, down or off".

## Project layout

```
ai_stock_platform/
├── api/
│   └── main.py                      # FastAPI app: REST endpoints + serves the frontend
├── auth/
│   ├── passwords.py                 # password hashing + session tokens for email/password accounts
│   ├── rate_limit.py                # throttles repeated failed sign-ins per email and per IP
│   ├── firebase_auth.py             # verifies Firebase ID tokens (plus local demo mode)
│   └── README.md                    # Firebase project setup + frontend sign-in snippet
├── frontend/                        # static dashboard pages, served by the API
│   ├── index.html                   # overview
│   ├── market.html                  # searchable stock trading + market details
│   ├── portfolio.html               # holdings, sector allocation, trade history
│   ├── sentiment.html               # live news sentiment feed
│   ├── options.html                 # option trades + history
│   ├── autopilot.html               # rules-based autopilot: settings, preview, run, log
│   ├── billing.html                 # add cash to a portfolio
│   ├── styles.css                   # shared light/dark theme
│   └── ticker-picker.js             # ticker autocomplete used on Portfolio and Options
├── momentum/
│   ├── momentum_engine.py           # momentum math, sector/theme filters, stock search
│   └── market_data.py               # background service tracking the top ~3000 US stocks
├── fundamentals/
│   └── sec_edgar.py                 # revenue, earnings, cash flow, debt + filing links from SEC EDGAR
├── explain/
│   └── stock_explainer.py           # "Explain this stock": facts -> plain-English explanation (Claude or rules)
├── news_sentiment/
│   ├── news_sentiment_scraper.py    # Benzinga or RSS news -> sentiment via Claude (or local model)
│   ├── company_tickers.csv          # ~1,000 company names -> tickers, as headlines spell them
│   └── model/                       # optional local sentiment model (train + inference)
├── paper_trading/
│   └── paper_trading_engine.py      # simulated portfolios, trades, P/L (stored in PostgreSQL)
├── autopilot/
│   └── autopilot.py                 # autopilot decisions: what to buy and sell, and why
├── politician_trades/
│   └── politician_trades.py         # congressional trade disclosures via Quiver Quantitative
├── k8s/                             # Deployment, Service, Ingress + cert, HPA, PDB (Milestone 5)
├── deploy/
│   ├── gke.sh                       # Milestone 5: the GKE cluster and global IP, then applies k8s/
│   ├── gcp.sh                       # budget, firewall, static IP, and the VM as the app's service account
│   ├── docker_deploy.sh             # pulls an image tag and runs it on the VM
│   ├── milestone4.sh                # Milestone 4: Cloud SQL (private IP), bucket, secrets, service account
│   ├── migrate_data.sh              # Milestone 4, once: Firestore -> Cloud SQL with row counts
│   ├── maintenance/                 # "Under maintenance" page served during migrations
│   └── registry-cleanup-policy.json # Artifact Registry: keep 5 newest + v1
├── db/
│   ├── migrations/001_initial.sql   # the tables (CREATE TABLE ...), applied by db/migrate.py
│   ├── migrate.py                   # applies pending migrations at startup or by hand
│   ├── connection.py                # PostgreSQL connection settings (DB_* variables)
│   ├── firestore_to_postgres.py     # one-off copy of the Firestore data, with row counts
│   └── find_duplicate_emails.py     # read-only: lists emails used by more than one account
├── cloud/
│   ├── blobs.py                     # files: the storage bucket on the VM, a local folder elsewhere
│   └── secrets.py                   # loads passwords and API keys from Secret Manager at startup
├── docs/
│   ├── HANDOFF.md                   # developer guide: setup, architecture, gotchas, next tasks
│   ├── PROJECT_STATUS.md            # current status and roadmap
│   ├── DEVELOPMENT.md               # local setup with a Postgres container
│   ├── deploy/                      # milestone write-ups, slides, row counts, video scripts
│   └── session-logs/                # what each working session changed
├── tests/                           # pytest suite
├── Dockerfile, .dockerignore        # the app image
├── docker-compose*.yml              # shared, laptop (override) and VM files
├── requirements.txt                 # app dependencies (requirements-dev.txt adds test tools)
└── README.md
```

## Setup

Requires Python 3.11+.

```bash
python -m venv .venv
source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt   # app + test tools
```

### Environment variables

| Variable | Needed for | Notes |
|---|---|---|
| `ANTHROPIC_API_KEY` | News sentiment | Used to classify headlines with Claude (Haiku 4.5, structured outputs). Without it, a keyword fallback is used |
| `SENTIMENT_BACKEND` | News sentiment | `claude` (default) or `local` — `local` needs a trained model, see `news_sentiment/model/train_sentiment_model.py` |
| `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_SSLMODE` | Database | PostgreSQL connection. Defaults: `localhost:5432`, database `mahokshahvata`, user `app`, no password (a local container that trusts local connections). On the VM: Cloud SQL's private IP, with the password from Secret Manager |
| `DATA_BUCKET` | Files (VM) | Storage bucket for the market cache, sentiment history and profile photos. Unset locally: files go to `DATA_DIR` (default `.data/`) |
| `SECRETS_PROJECT` | Secrets (VM) | GCP project whose Secret Manager holds `db-password`, `anthropic-api-key` and the optional provider keys; loaded at startup. Unset locally: `.env` is used |
| `FIREBASE_PROJECT_ID` | Google sign-in | Firebase project whose ID tokens are accepted (default `mahokshahvata`). No key file is needed — see [auth/README.md](auth/README.md) |
| `USE_DEMO_AUTH` | Local development | `true` enables the shared demo account ("Continue with demo account" on the sign-in page, token `demo-token`). Leave it off in any shared deployment |
| `QUIVER_API_KEY` | Politician trades | Free-tier key from quiverquant.com, used by `POST /politicians/refresh` |
| `MARKET_UNIVERSE_SIZE` | Market data | How many of the largest US stocks to track (default 3000) |
| `MASSIVE_API_KEY` | Market data (optional) | Use [Massive](https://massive.com) (formerly Polygon.io) for quotes and price history instead of the free Nasdaq/Yahoo sources. See [Data providers](#data-providers) |
| `BENZINGA_API_KEY` | News sentiment (optional) | Use Benzinga's ticker-tagged news instead of RSS feeds |
| `SEC_USER_AGENT` | Fundamentals | SEC requires an app name and contact email, e.g. `"Mahokshahvata you@example.com"`. Defaults to a placeholder; set your own |
| `ALLOWED_ORIGINS` | Hosting the frontend elsewhere | Comma-separated origins allowed by CORS. Defaults to `localhost`/`127.0.0.1` on ports 8000 and 5500 |

Put these in a `.env` file in the project folder; the server loads it on
startup (variables already set in your shell take priority). `.env` is
gitignored, so keys are never committed:

```bash
# .env
ANTHROPIC_API_KEY=sk-ant-...
USE_DEMO_AUTH=true
```

Never commit keys or the Firebase service-account file; `.gitignore`
already excludes `.env` and `*serviceAccountKey*.json`.

## Running the app

For local development (demo auth enables the "Continue with demo account"
button; email/password accounts work either way):

```bash
# with USE_DEMO_AUTH=true and your ANTHROPIC_API_KEY in .env (see above)
uvicorn api.main:app --reload
```

Then open:

- `http://localhost:8000/` — the dashboard (redirects to sign-in first)
- `http://localhost:8000/docs` — interactive API docs (auto-generated by FastAPI)

### With Docker

Everything in containers, with a local PostgreSQL (no cloud credentials
needed, nothing touches real data):

```bash
docker compose up --build        # then open http://localhost
```

The app sits behind Caddy on port 80; the database and files are kept in the
`pg-data` and `app-data` volumes across restarts. Your `.env` (e.g.
`ANTHROPIC_API_KEY`) is passed in at run time on laptops only, never built into
the image; the VM has no `.env` at all.

To deploy: build and push a version, then run it on the VM (which needs only
Docker). On the VM, every piece of state lives outside it: Cloud SQL (private
IP), a Cloud Storage bucket and Secret Manager, reached as the VM's own service
account. See [docs/deploy/MILESTONE4.md](docs/deploy/MILESTONE4.md).

```bash
IMG=us-central1-docker.pkg.dev/project-262a2026-879b-4b49-88e/mahokshahvata/app
docker buildx build --platform linux/amd64,linux/arm64 -t "${IMG}:v7" --push .
kubectl set image deployment/app app="${IMG}:v7"   # GKE: rolling update, never below 2 ready pods
kubectl rollout undo deployment/app                # roll back
```

Keep the tag in `k8s/deployment.yaml` in step. The VM path (`TAG=v6 ./deploy/docker_deploy.sh`)
still works, but stop GKE first: two deployments would share one database.

Images before `v3` used Firestore and a key file, so rolling back past `v3` would
need the Milestone 3 setup. Other scripts:

| Script | Does |
|---|---|
| `./deploy/gke.sh` | Creates the GKE cluster and global IP, then `kubectl apply -f k8s/`; `--delete` tears both down. See [MILESTONE5.md](docs/deploy/MILESTONE5.md) |
| `./deploy/milestone4.sh` | Creates or updates Cloud SQL (private IP only), the bucket, the secrets and the `mahokshahvata-vm` service account; `--switch` moves the VM onto it. Safe to re-run |
| `ALLOWED_IPS=… ./deploy/gcp.sh` | Budget alerts, firewall, static IP, and the VM (as the app's service account). Rebuilding a deleted VM is this plus `docker_deploy.sh`, about 10 minutes |
| `TAG=… ./deploy/migrate_data.sh` | The one-time Firestore → Cloud SQL copy (done Oct 18; it refuses a database that already has rows) |

The production database has no public IP, so database commands run inside a pod, e.g.
`kubectl exec deploy/app -- python -m db.migrate --status`.

### Milestone write-ups

| Milestone | Write-up | Submission files |
|---|---|---|
| 3: containers | [docs/deploy/MILESTONE3.md](docs/deploy/MILESTONE3.md) | [slides](docs/deploy/Milestone3_Containers.pptx), [video runbook](docs/deploy/Milestone3_Video_Runbook.md) |
| 4: state out of the VM | [docs/deploy/MILESTONE4.md](docs/deploy/MILESTONE4.md) | [slides](docs/deploy/Milestone4_State.pptx), [1-page analysis](docs/deploy/Milestone4_Written_Analysis.pdf), [row counts](docs/deploy/row_counts.txt), [video script](docs/deploy/MILESTONE4_VIDEO.md) |
| 5: orchestration (GKE) | [docs/deploy/MILESTONE5.md](docs/deploy/MILESTONE5.md) | [slides](docs/deploy/Milestone5_Orchestration.pptx), [evidence](docs/deploy/evidence/) |
| 6: observability and automated deploys | [docs/deploy/MILESTONE6.md](docs/deploy/MILESTONE6.md) | [slides](docs/deploy/Milestone6_Observability.pptx), [1-page analysis](docs/deploy/Milestone6_Written_Analysis.pdf), [video script](docs/deploy/MILESTONE6_VIDEO_SCRIPT.md), [evidence](docs/deploy/evidence/) |

### Market data

The server tracks the largest US-listed common stocks by market cap (3000 by
default, roughly the Russell 3000; the live site uses 4000) in a background thread started with the app:

- **Stock list and prices** come from Nasdaq's stock screener, refreshed
  every 5 minutes (prices are delayed ~15 minutes).
- **90-day price history** comes from yfinance, refreshed every 6 hours.
  Momentum is the latest price vs. the price 90 trading days ago.

The snapshot is saved to `momentum/market_cache.json` (gitignored), so
restarts are instant. The very first start takes about 2 minutes while the
history downloads; until then `/momentum` returns `status.warming_up: true`.

### Paper-trading rules

Stock trades are market orders, like a real broker's:

- They execute at the current market price (the tracked ~15-min-delayed
  quote); any price the client sends is ignored.
- Order by **shares** (`quantity`, fractions allowed to 6 decimals) or by
  **dollar amount** (`amount`, e.g. "$100 of AAPL").
- Buys need enough cash and sells need enough shares; a rejected order
  says how many shares the cash would buy (or how many you own).
- $1 minimum order, except that a whole position can always be sold.
- Buys round the cost up to the cent and sells round proceeds down, so
  rounding can never create money.
- `POST /portfolio/{id}/trade-preview` returns exactly what an order would
  do without placing it; the Portfolio page uses it as a live preview.

Options premiums are entered by hand (there's no free options price feed), so
they're checked against bounds every real option obeys: a buy costs at least
its intrinsic value (what exercising now is worth) and at most the stock price
(calls) or the strike (puts); a sale gets at most the higher of today's
intrinsic value and what was paid, so a profit needs the stock to move.
P/L is the account value (stocks at market price, options at cost, plus
cash) minus everything deposited.

### Autopilot

The Autopilot page (`/autopilot.html`) paper-trades a portfolio by fixed
rules, in `autopilot/autopilot.py`. It is off by default, and it manages only
the stocks it bought itself: your own holdings and options are never touched.

- **Buys** from the 500 largest stocks: rising over 90 days and beating the
  S&P 500, never with negative news. Good news on a rising trend goes first,
  then the strongest against the S&P 500. Positions are equal-sized.
- **Sells** its own positions on a stop-loss (down X% from cost), a 90-day
  trend turned negative, falling 10+ points behind the S&P 500, or negative
  news while trailing it.
- **Guardrails** (per portfolio): most stocks held, most in one stock (%),
  cash kept aside (%), stop-loss (%), most trades per run, and a daily loss
  limit: if the portfolio is down that much since its last close, it pauses
  itself and trades nothing until turned back on.
- **Preview** shows the planned trades with a reason for each; **Run now**
  places them at the same tracked quotes as manual orders. Every run is
  logged, and its trades show "by Autopilot" in the trade history.
- It trades only while the US market is open (`momentum/market_calendar.py`:
  weekdays 9:30-16:00 New York, minus NYSE holidays, 13:00 early closes).
  When closed, Run now is refused and Preview is labelled as using the last
  closing prices. When on, it runs once each trading day from 10:00 until 30
  minutes before the close, and skips runs while prices are loading or stale.
  Set `AUTOPILOT_SCHEDULER=off` to disable the schedule.
- `python autopilot/backtest_intraday.py` replays the buy rules on the last
  ~60 trading days with 5-minute data: picks each morning, buys at 10:00,
  tracks the basket to the close next to SPY. It ignores news, the quote
  delay and sell rules, and uses today's 500 largest stocks.


The **AI** and **Growth** filters are rules, recomputed on every refresh
(edit them in `momentum/momentum_engine.py`):
- **AI:** $20B+ companies in Nasdaq's semiconductor, software, data-processing,
  computer-hardware and networking industries, plus a few anchors whose
  industry label hides their AI business (e.g. Amazon, filed under retail).
- **Growth:** $10B+ companies up at least 20% over 90 days and beating the
  S&P 500.

`/momentum` also returns `status.quotes_updated_at`, `status.price_source`
and `status.stale` (no successful price refresh in 10 minutes), plus `market`:
whether the US market is open now, with its closing time or next open. The Market
page and the Portfolio trade form show the price time and source, and warn
when prices are stale.

## Data providers

Every paid provider is optional. With no keys set, the app uses only free
sources and behaves exactly as described above.

| Data | Default (free) | Optional upgrade | Key |
|---|---|---|---|
| Stock list, sector, market cap | Nasdaq screener | (kept: Massive has no sector field) | |
| Quotes (price, day change, volume) | Nasdaq screener, ~15 min delayed | Massive full-market snapshot | `MASSIVE_API_KEY` |
| 90-day price history | yfinance, ~3000 tickers in batches | Massive "grouped daily" (2 requests for the whole market) | `MASSIVE_API_KEY` |
| Company fundamentals + filings | SEC EDGAR (free, always on) | | `SEC_USER_AGENT` (contact, not a key) |
| News for sentiment | RSS feeds + company-name matching | Benzinga Newsfeed API (articles already tagged with tickers) | `BENZINGA_API_KEY` |

If a paid provider fails (bad key, plan limit, outage), the app logs a
warning and falls back to the free source for that refresh.

**Massive (formerly Polygon.io).** `momentum/market_data.py` calls
`https://api.massive.com` with a Bearer token:
- `GET /v2/snapshot/locale/us/markets/stocks/tickers` every 5 min for prices.
  Starter/Developer plans are 15-min delayed; Advanced/Business are real-time.
- `GET /v2/aggs/grouped/locale/us/market/stocks/{date}` for the latest trading
  day and the day ~90 trading days earlier, stepping back over weekends and
  holidays. SPY stands in for the S&P 500 in relative strength.
- Differences from yfinance: Massive's `adjusted=true` adjusts for **splits
  only** (yfinance also adjusts for dividends), and the lookback start is a
  calendar approximation of 90 trading days. Momentum can differ by a
  fraction of a percent, more for high-dividend stocks.
- **Before going live with users**, request a Massive **business plan that
  permits displaying data to your users**. Individual plans are for personal
  use.

**SEC EDGAR.** `fundamentals/sec_edgar.py` reads the ticker→CIK map,
`companyfacts` (XBRL financials) and `submissions` (filing list). No key is
needed, but SEC requires a User-Agent with a contact email and allows at most
10 requests/second. Results are cached per company for 6 hours. Reporting is
normalized:
- For each metric, it uses whichever XBRL tag has the newest data, because
  companies rename tags (e.g. Apple's revenue).
- For each period, it keeps the most recently filed value, so restatements win.
- Annual vs quarterly is decided by the period length. Quarterly cash flow is
  year-to-date in 10-Qs, so cash flow is annual only.
- For IFRS filers (20-F), it uses `ifrs-full` tags and prefers USD values.
  These companies have no quarterly XBRL.
- Balance-sheet values more than two years old are dropped rather than shown
  as "latest".

**Benzinga.** `news_sentiment_scraper.py` calls
`https://api.benzinga.com/api/v2/news` (token in the query string, JSON via
the `accept` header). Each article's `stocks` list sets its tickers directly,
so it skips company-name matching. Claude's label cache is keyed on article
id + `updated` time, so an edited article is re-classified. If Benzinga
returns nothing or fails, the RSS feeds are used.

**Headline → ticker matching (RSS).** Without Benzinga, each headline is
tagged with the stocks it names, from `company_tickers.csv` plus the cleaned
names of the 1,000 largest tracked stocks:

- Names match case-sensitively and as whole words, so "an apple a day" isn't
  Apple. Names that are everyday words ("Target", "Shell", "Delta", "Nasdaq",
  which usually means the index) are skipped (`AMBIGUOUS_NAMES`).
- People and organizations that share a company's name ("Harrison Ford",
  "Tom Ford", "Ford Foundation", "Lilly Singh") are ignored.
- Explicit tickers count: `$NVDA`, `(NASDAQ: NVDA)`, and a bare ticker in
  brackets after a name, like "Chewy (CHWY) vs. Petco (WOOF)". A bare ticker
  only counts if it's a tracked symbol and not a common abbreviation that is
  also a ticker, like (AI), (IT) or (PM).
- Company names from the screener are cleaned before matching: "SAP SE ADS"
  becomes "SAP", "Willis Towers Watson Public Limited Company" becomes
  "Willis Towers Watson", and bonds, notes and preferred shares are skipped.

On 99 live headlines (Oct 3, 2026), this found 48 of the 49 tracked stocks
named in titles, with no wrong tags. The one miss was "American" (American
Airlines), which is too common a word to match.

**Not built yet: streaming quotes.** A WebSocket client subscribed to
watchlists and holdings would make the trade screen real-time. It needs a
Massive plan with WebSocket access and a new dependency, so it waits until a
plan is chosen. Until then, prices refresh every 5 minutes and the UI shows
the price time and source and warns when prices are stale.

## Accounts and sign-in

Every page except `/login.html` requires sign-in; signed-out visitors are
sent to the sign-in page and returned where they were afterwards.

- **Storage:** users, sessions and portfolios live in PostgreSQL (Cloud SQL on
  a private IP in production); the tables are in `db/migrations/001_initial.sql`.
- **Email and password accounts** are stored in the `users` table.
  Passwords are hashed with scrypt and a per-user salt
  (`auth/passwords.py`); the plain password is never stored.
- **Google accounts:** "Continue with Google" opens Firebase's Google popup;
  the server checks the resulting Firebase ID token (`POST /auth/google`) and
  starts a normal session. Checking the token needs only the Firebase project
  id (no key file), plus the site's address in Firebase Authentication's
  authorized domains.
- **Sessions:** signing in creates a random token that the browser keeps in
  `localStorage` and sends as `Authorization: Bearer <token>`. The `sessions`
  table stores only its SHA-256 hash, with a 30-day expiry. Logging out
  deletes it; changing the password deletes the user's other sessions.
- **Sign-in throttling:** after 5 failed sign-ins for one email, or 20 from
  one IP address, within 15 minutes, `POST /auth/login` returns 429 ("Too many
  sign-in attempts. Try again in N minutes", with `Retry-After`) until the
  oldest failure is 15 minutes old, even for the right password. A successful
  sign-in clears that email's count. Counts are in memory (`auth/rate_limit.py`),
  so a restart clears them.
- **Sign-in history:** every register, login, failed login, throttled login
  and logout is recorded in the `auth_events` table (user, method, IP, browser, time).
- **One account per email**, whatever the sign-in method:
  - Registering, or changing a profile email, to an address another account
    uses is refused (409). When that account uses Google, the message says so.
  - A first Google sign-in whose email already has an account signs into that
    account (same portfolios) instead of creating a second one, provided Google
    has verified the email. Otherwise it's refused (409).
  - Joining makes it a Google account: the password is turned off and its other
    browsers are signed out. The email was never verified when the password
    was set, so otherwise someone could register another person's email first
    and keep a way in after that person signs in with Google.
  - Signing in with a password on a Google account returns 400 "This account
    signs in with Google".
  - Duplicates created before this rule are not merged automatically. List them
    with `python deploy/find_duplicate_emails.py` (read-only).
- **Error messages on the sign-in page** say what to do next: an email that
  already has an account offers "Sign in instead" or "Use a different email";
  a wrong email or password offers "Create an account" or "Try again".
- **New accounts** start with a $100,000 simulated portfolio.
- **Profile page** (`/profile.html`, from the account menu): change name, and
  email and password for email/password accounts (Google accounts get both
  from Google), and upload a profile photo, shown in the account menu.
- **Demo account:** with `USE_DEMO_AUTH=true`, "Continue with demo account"
  signs in as the shared demo user (token `demo-token`).
- Each account only ever sees its own portfolios, holdings and trades.

## API overview

Endpoints marked 🔒 require `Authorization: Bearer <token>`: a session token
from `/auth/login`, a Firebase ID token, or `demo-token` in demo mode. Each
user only sees their own portfolios.

| Method | Path | |
|---|---|---|
| POST | `/auth/google` | Exchange a Firebase ID token from the Google popup (`id_token`) for a session token. An email that already has an account signs into it; 409 if the email is taken and unverified |
| POST | `/auth/register` | Create an email/password account (`name`, `email`, `password` of 8+ characters). Returns a session token; 409 if any account uses the email |
| POST | `/auth/login` | Sign in (`email`, `password`). Returns a session token; 401 for a wrong email or password, 400 if the account signs in with Google, 429 after too many failures |
| POST | `/auth/logout` | End this session |
| GET | `/auth/me` 🔒 | The signed-in user's profile |
| PATCH | `/auth/me` 🔒 | Change name, and email for email/password accounts; 409 if another account uses the email |
| POST | `/auth/me/photo` 🔒 | Upload a profile photo (multipart field `photo`; JPEG, PNG or WebP by content, up to 2 MB), stored in the storage bucket; replaces the old one |
| GET | `/auth/me/photo` 🔒 | Your profile photo (private: served only to its owner, never from a public URL) |
| DELETE | `/auth/me/photo` 🔒 | Remove it from the bucket |
| POST | `/auth/password` 🔒 | Change password (`current_password`, `new_password`); signs out other sessions |
| GET | `/health` | Health check |
| GET | `/momentum?top=50&offset=0` | Tracked stocks ranked by momentum. Also takes `q` (search ticker/company/sector), `sector` (name, alias like `Tech`, or theme like `AI`) and `sort` (`momentum`, `market_cap`, `day_change`, `volume`) |
| GET | `/news-sentiment` | Latest headlines with sentiment; each has `affected`: the stocks it names (or, for sector-wide news, the largest stocks in those sectors) with a Good / Bad / Wait / No clear signal verdict from the headline's tone and the stock's 90-day trend. Plus `suggestions` (including `picks`: stocks with positive news on a rising 90-day trend, shown as "Good to invest in right now"): stocks and sectors in the news next to their current market condition. `refresh=true` refetches (at most once a minute; otherwise cached 5 min) |
| GET | `/price-history/{ticker}` | Daily closes for the 90-day momentum window (yfinance, cached 1 hour), used by the Market page chart |
| GET | `/fundamentals/{ticker}` | Revenue, net income, diluted EPS, operating cash flow (last 4 years), latest quarter, long-term debt, and links to recent SEC filings |
| GET | `/explain/{ticker}` | Plain-English explanation of one stock (why it's moving, trend vs S&P 500 and sector, financials, risks) from the app's prices, headlines and SEC data. Written by Claude when `ANTHROPIC_API_KEY` is set, otherwise by fixed rules; cached 15 min; requires sign-in |
| GET | `/politicians` | Politicians with disclosed trades |
| GET | `/politicians/{name}/trades` | One politician's trades |
| POST | `/politicians/refresh` 🔒 | Pull fresh data from Quiver into the local cache |
| GET | `/portfolio` 🔒 | List your portfolios |
| POST | `/portfolio/default` 🔒 | The portfolio the pages use: your most recent one, created with $100,000 on first visit |
| POST | `/portfolio` 🔒 | Create a portfolio (`name`, `starting_capital`) |
| POST | `/portfolio/{id}/build` 🔒 | Build it from the top momentum names among the 500 largest stocks |
| GET | `/portfolio/{id}` 🔒 | Portfolio summary, stocks valued at live prices, P/L vs deposits |
| POST | `/portfolio/{id}/mark-to-market` 🔒 | Record today's value at the tracked prices (for the performance chart) |
| POST | `/portfolio/{id}/cash` 🔒 | Add cash (`amount` > 0) |
| POST | `/portfolio/{id}/trade-preview` 🔒 | What a market order would do (shares, cost, cash after, or why it's rejected); places nothing |
| POST | `/portfolio/{id}/trade-stock` 🔒 | Market order: `ticker`, `side` (`BUY`/`SELL`) and either `quantity` (shares) or `amount` (dollars) |
| POST | `/portfolio/{id}/trade-option` 🔒 | Buy/sell a call or put |
| GET | `/portfolio/{id}/history` 🔒 | Daily portfolio value history (for the performance chart) |
| GET | `/portfolio/{id}/trade-history` 🔒 | Trade history (autopilot trades have `source: "autopilot"`) |
| GET | `/portfolio/{id}/autopilot` 🔒 | Autopilot status, settings and limits, managed stocks, last 20 runs |
| PUT | `/portfolio/{id}/autopilot` 🔒 | Turn it on or off (`enabled`) and change limits (`max_positions`, `max_position_pct`, `cash_reserve_pct`, `stop_loss_pct`, `daily_loss_limit_pct`, `max_trades_per_run`, `use_news`) |
| POST | `/portfolio/{id}/autopilot/preview` 🔒 | The trades it would make now, with reasons; places nothing |
| POST | `/portfolio/{id}/autopilot/run` 🔒 | Run it once now and log the run |

Example (demo mode):

```bash
# Sign in (or use "Authorization: Bearer demo-token" with USE_DEMO_AUTH=true)
TOKEN=$(curl -s -X POST http://localhost:8000/auth/register -H "Content-Type: application/json" \
  -d '{"name": "Ada", "email": "ada@example.com", "password": "correct-horse"}' | python -c "import json,sys; print(json.load(sys.stdin)['token'])")
AUTH="Authorization: Bearer $TOKEN"

curl -X POST http://localhost:8000/portfolio -H "$AUTH" \
  -H "Content-Type: application/json" \
  -d '{"name": "My Portfolio", "starting_capital": 1000}'

curl -X POST http://localhost:8000/portfolio/1/build -H "$AUTH" \
  -H "Content-Type: application/json" \
  -d '{"max_positions": 5}'

# Invest $100 in AAPL at the market price (fractional shares)
curl -X POST http://localhost:8000/portfolio/1/trade-stock -H "$AUTH" \
  -H "Content-Type: application/json" \
  -d '{"ticker": "AAPL", "side": "BUY", "amount": 100}'

curl http://localhost:8000/portfolio/1 -H "$AUTH"
```

## Running pieces standalone

```bash
python momentum/momentum_engine.py                  # default universe
python momentum/momentum_engine.py AAPL MSFT NVDA   # custom tickers
python -m news_sentiment.news_sentiment_scraper
python -m politician_trades.politician_trades       # needs QUIVER_API_KEY and the database
```

## Tests

Start a local PostgreSQL first (one `docker run`, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)), then:

```bash
pytest
```

## Known limitations / next steps

See [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md) for the full roadmap.

- **Accounts** have no email verification or password reset (the app
  sends no email). Add both before opening the app to the public. A forgotten password currently
  means a locked-out account. Email verification would also let a joined
  account keep its password (see [Accounts and sign-in](#accounts-and-sign-in)).
- **Sign-in history** (`auth_events`, with IP and browser) is kept forever;
  add a retention limit before real users sign up.
- **Market data** defaults to free, unofficial sources: Nasdaq's screener
  API and yfinance. Prices are ~15 minutes delayed and either source can
  change or rate-limit without notice. Set `MASSIVE_API_KEY` to use Massive
  instead (see [Data providers](#data-providers)). Streaming quotes are not
  built yet.
- **News sentiment** caches Claude's label per article, but only in memory,
  so a restart re-classifies current headlines. Without `BENZINGA_API_KEY`,
  headlines are matched to companies by name and explicit tickers, which
  still misses nicknames not in `company_tickers.csv` and names that are
  everyday words (e.g. "American" for American Airlines). If the feed has no relevant headlines, it returns
  a curated demo fallback.
- **Building a portfolio from momentum** (`POST /portfolio/{id}/build`) buys
  whole shares only; leftover cash stays as cash. Manual orders can be
  fractional.
- **One uvicorn worker per pod** — each replica runs its own market-data thread.
  The autopilot scheduler runs in only one replica at a time (a Postgres advisory
  lock), and trades lock the portfolio row, so replicas are safe. The sign-in rate
  limit and the sentiment cache are per pod.
- **News is refreshed on demand** — market data refreshes in a background
  thread and the autopilot runs on its own schedule, but headlines are only
  fetched when `/news-sentiment` is called (cached 5 minutes).
- **Single zone** — the GKE cluster (`us-central1-a`) and Cloud SQL (`us-central1-c`,
  no standby) are each zonal; a lost pod or node heals itself, a lost zone does not.
  Data is protected by 7 daily backups.
