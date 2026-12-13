# Project Status

_Last updated: 2026-12-13 (everything switched off, nothing deleted except the VM's public IP; about $2–3/month)_

Picking this up? Read [HANDOFF.md](HANDOFF.md) first (setup, architecture,
gotchas, and a starting point for each open task).

**Dec 13: switched off.** After a final backup (`backups/daily_2026-12-13.dump` in the
bucket) the VM was stopped and its static IP released (an unattached IP would cost more than
a running one). The site is offline. CI still tests every push; the deploy job runs only when
the repo variable `SITE_HOST` is set, and it isn't. Only Cloud SQL's stopped disk is still
billed (~$2–3/month). To turn it back on, see the README section "Hosting: off (current), how
to turn it back on".

**Dec 11: free-tier hosting.** The site moved to https://34-122-164-209.sslip.io on the free
e2-micro VM: app, PostgreSQL and Caddy (Let's Encrypt) in Docker (`docker-compose.free.yml`).
The database was copied from Cloud SQL with pg_dump/pg_restore; all 10 tables matched row
for row. Downtime was about 10 minutes. GKE is at 0 nodes with its load balancer removed, and
Cloud SQL is stopped; nothing was deleted. The pipeline now deploys by moving the image tag
`live`, which the VM pulls every 2 minutes, and rolls back by moving it back. Daily database
backups go to the storage bucket. Expected bill: about $3.65/month for the VM's IP, plus
~$10/month for the parked Cloud SQL disk and the reserved GKE IP until those are deleted.
Details and the way back to Kubernetes: README, "Hosting".

**Nov 20: low-cost mode.** After the course presentation the site was shrunk for 1–10
users. It stays online at the same link: HPA 1–2 replicas (was 2–4), node pool autoscaling
1–2 nodes (was 2–3), PDB `maxUnavailable: 1` (was `minAvailable: 1`, which would block
every eviction with only 1 pod), app CPU request 100m with an HPA target of 300% (250m and
60% didn't fit next to GKE's system pods on one node). This cuts the cost from about $85 to $55–60 a month.
The trade-off is about a minute of downtime when the single pod is replaced. How to switch
between low-cost, full and off is in the README section
["Hosting"](../README.md#hosting-free-tier-current-and-how-to-switch-back-to-kubernetes) (the Kubernetes modes are in `git show 80bea70:README.md`).

## Nov 19: stock list raised to 4,000

`MARKET_UNIVERSE_SIZE=4000` was set on the live Deployment (`kubectl set env`,
rolling restart, no downtime) and added to `k8s/deployment.yaml`. The list now
reaches down to about $94M market value (5,355 US stocks pass the filter in all).
The autopilot is unchanged: it still picks only from the largest stocks. To undo:
`kubectl set env deployment/app MARKET_UNIVERSE_SIZE=3000`.

**Anthropic (ANT) added the same night.** Anthropic listed on Nasdaq on Nov 19,
before Nasdaq's screener (our stock list) included it. New listings named in
`MARKET_EXTRA_TICKERS` (default `ANT`) are now looked up on Yahoo and added until
the screener lists them, and a stock on its first trading day is measured from
its first trade instead of being skipped. ANT is also in the AI theme.

## Current state (Nov 18)

**Running again since Nov 18, ~17:50 UTC** (restarted by Tharun with the steps below; verified:
all pages 200, `/ready` 200, HTTPS certificate valid, Milestone 6 image `9239754…`, 0 error
log lines, the 5xx alert enabled, Google sign-in domain authorized). Cost while running:
about $85/month. A new Anthropic key (Secret Manager version 2) was added the same day; all
headlines are labelled by Claude again.

**It had been paused Nov 9, 08:16–08:21 UTC** (by Siddhardha, after the Milestone 6 demo):
Cloud SQL is stopped (`activationPolicy: NEVER`), the GKE node pool is at 0 nodes, the
HTTPS load balancer's forwarding rules are gone, and the old VM is stopped. The site
doesn't answer while paused. Data is safe: Cloud SQL keeps its disk and backups.
Still billed while paused: two reserved static IPs (`34.8.137.93`, `34.122.164.209`),
Cloud SQL's 10 GB disk, the stopped VM's disk and the image registry: roughly
$15–20/month.

### Restarting after a pause (in this order)

Checked Nov 18 against the paused cluster: the Deployment is scaled to **0 replicas**, the
**Ingress (load balancer) was deleted**, node autoscaling is off, and the node pool has 0
nodes. Kept and still valid: the reserved IP `34.8.137.93`, the managed certificate for
`34-8-137-93.sslip.io` (Active until Jan 2027), the Service, HPA, PDB and the Deployment
itself (image `app:9239754…`, the last pipeline deploy).

1. **Start Cloud SQL and wait until `RUNNABLE`** (10–15 min). Pods that start before the
   database crash-loop until it is up, as on Nov 8.
   ```bash
   gcloud sql instances patch mahokshahvata-db --activation-policy=ALWAYS --project project-262a2026-879b-4b49-88e
   gcloud sql instances describe mahokshahvata-db --project project-262a2026-879b-4b49-88e --format='value(state)'
   ```
2. **Bring the nodes back, with autoscaling on:**
   ```bash
   gcloud container clusters update mahokshahvata --zone us-central1-a --project project-262a2026-879b-4b49-88e --node-pool pool-medium --enable-autoscaling --min-nodes 2 --max-nodes 3
   gcloud container clusters resize mahokshahvata --zone us-central1-a --project project-262a2026-879b-4b49-88e --node-pool pool-medium --num-nodes 2
   ```
3. **Scale the app back up.** The HPA can't scale up from 0, so set it once; the HPA takes over from 2:
   ```bash
   kubectl scale deployment/app --replicas=2
   kubectl rollout status deployment/app --timeout=10m
   ```
4. **Re-create the load balancer by applying only the Ingress file:**
   ```bash
   kubectl apply -f k8s/ingress.yaml
   ```
   **Don't run `kubectl apply -f k8s/`:** `k8s/deployment.yaml` still names image `app:v6`
   (Milestone 5), so it would roll the app back to old code. The pipeline sets the image.
   The load balancer takes about 5–10 minutes to come up; the certificate is already Active.
5. **Check:** https://34-8-137-93.sslip.io/health shows the deployed commit, and `/ready`
   returns `{"status":"ready"}`.

Before restarting, add a working Anthropic key as a new version of the `anthropic-api-key`
secret, or headlines fall back to keyword matching (see Open issues). `kubectl` needs the
GKE plugin: `gcloud components install gke-gcloud-auth-plugin`.

To pause again, reverse the order: `kubectl scale deployment/app --replicas=0`, nodes to 0,
then Cloud SQL `--activation-policy=NEVER`. Keep the Ingress if you'll restart soon (it costs
about $18/month); deleting it is what removed the load balancer this time.

**While paused, every push to `master` still starts the deploy pipeline,** which can't
deploy to a cluster with no nodes and ends red after trying to roll back. For docs-only
commits while paused, put `[skip ci]` in the commit message, or cancel the run
(`gh run cancel <id>`) before its deploy job starts.

### Open issues

- ~~**The Anthropic API key is rejected**~~ Fixed Nov 18: a new key was added as version 2
  of `anthropic-api-key` and the pods were restarted; 36 of 36 headlines labelled by Claude,
  no 401s. To rotate it again: add a new version, then `kubectl rollout restart deployment/app`.
- **`GET /debug/fail` is public.** It returns a 500 on purpose for the Milestone 6 alert
  demo, so anyone who calls it triggers the alert email. Remove it or put it behind
  sign-in after grading.
- **Shutdown after final grading:** `./deploy/gke.sh --delete` (cluster + global IP),
  then the VM, its IP and Cloud SQL (see the cost notes in this file's history and
  `terraform/` for the full list of resources).

## Where we were at Milestone 5 (Oct 24)

**Live on GKE at https://34-8-137-93.sslip.io.** 2–4 replicas (autoscaled on
CPU, PodDisruptionBudget, self-healing) run behind a Google HTTPS load balancer
with a managed certificate; http redirects to https (see
[deploy/MILESTONE5.md](deploy/MILESTONE5.md)). Data is in Cloud SQL for
PostgreSQL on a private IP, files are in a private Cloud Storage bucket, and keys
are in Secret Manager, all reached as the `mahokshahvata-vm` service account with
no key files. The old VM (http://34.122.164.209) still exists with its app stopped. The app tracks the 4,000 largest US
stocks (3,000 until Nov 19) (~15 min delayed), reads live news with Claude, and lets each user
paper-trade stocks and options. The same image (`app:v6`) runs on laptops with
`docker compose up` (with a local Postgres) and on GKE. 162 automated tests
pass, and GitHub Actions runs them against Postgres plus a Docker build on every push.

## What works today

| Area | What a user can do |
|---|---|
| **Sign-in** | Create an account with email and password, or Continue with Google. One account per email; 30-day sessions; clear messages for a taken email or a wrong password |
| **Profile** | Change name; email and password for email accounts (changing the password signs out other devices); upload a profile photo (stored in the bucket, shown in the account menu) |
| **Overview** | Account value, P/L, risk level, holdings; live Top Movers per sector (AI / Tech / Health / Energy) |
| **Market** | Search, sort and filter the 4,000 largest US stocks; stock detail with a real 90-day price chart, SEC fundamentals, related news, and **Explain this stock** (a plain-English summary by Claude, or by rules without a key) |
| **Portfolio** | Holdings at live prices; P/L against money deposited; sector breakdown; daily value chart; market-order trading by shares or dollars (fractional, $1 minimum, cash checks); trade history |
| **Sentiment** | Headlines from 4 RSS sources (or Benzinga), labelled by Claude Haiku 4.5; each headline tagged with the stocks it names (48 of 49 found on a live test, no wrong tags); Good / Bad / Wait verdicts; "Good to invest in right now" picks |
| **Options** | Buy and close calls and puts with a cost preview; open positions; options history |
| **Billing** | Add funds; cash / allocation / risk views |
| **Autopilot** | Rules-based paper trading of a portfolio: preview planned trades with reasons, run now or once each weekday, guardrails and a daily-loss kill switch; touches only stocks it bought |

Behind the scenes:
- **Hosting:** Docker image (non-root, health-checked, no secrets inside) in
  Artifact Registry; the VM runs it with Docker Compose behind Caddy. Deploy or
  roll back with `TAG=<version> ./deploy/docker_deploy.sh`. See
  [deploy/MILESTONE3.md](deploy/MILESTONE3.md) and [deploy/MILESTONE4.md](deploy/MILESTONE4.md).
- **Data:** Cloud SQL PostgreSQL 16 (`mahokshahvata-db`, private IP only, TLS,
  daily backups), tables from `db/migrations/`; files in
  `gs://project-262a2026-879b-4b49-88e-app-data`; secrets in Secret Manager.
  Firestore still holds the Milestone 3 copy, unused.
- **Cost controls:** $50 budget with alerts at 10/20/25/50/100% plus a $100
  budget; free-tier e2-micro; registry cleanup policy; capped container logs.
  Current spend is $0.00 after the free tier.
- **Team workflow:** both of us push to `master`; a Claude Code hook warns
  before committing or pushing when the other has pushed (local setting, not
  committed).

## What's left

### Security and accounts
1. ~~**Sign-in rate limiting.**~~ ✅ Done Oct 17: 5 failures per email or 20
   per IP in 15 minutes return 429 (`auth/rate_limit.py`, in memory).
2. **Forgot password (parked).** Needs a way to send email. Firebase can send
   reset emails only for accounts it manages, and our email/password accounts
   are managed by the app, so this needs either moving them to Firebase Auth or
   an email service (SendGrid, Gmail SMTP).
3. **Email verification** on registration (same email dependency as item 2).
   It would also let an account joined to Google keep its password.
4. **Sign-in history is kept forever** (`auth_events`, with IP and browser).
   Add a retention limit, e.g. 90 days.
5. **Duplicate emails from before the one-account rule** have not been checked
   on the real database: run `python deploy/find_duplicate_emails.py` with the
   Firebase Admin key.

### Placeholder content
6. ~~**Hardcoded labels**~~ ✅ Done Oct 17: Overview shows the news tone and
   "Sectors in the News" (tone + median momentum) from `/news-sentiment`;
   Market shows open/closed from the NYSE calendar; Portfolio its largest
   sector; Options its open positions.

### Backend features with no screen yet
7. **Build portfolio from momentum** (`POST /portfolio/{id}/build`).
8. **Multiple portfolios:** the API supports several per user; pages always use
   the most recent and there's no create/switch UI.
9. **Politician trades** (`/politicians/*`, needs `QUIVER_API_KEY`).

### Bigger features (not started)
10. **Watchlists and price alerts**, plus a per-stock performance drill-down.
11. **Options pricing:** premiums are typed by hand (no free options price
    feed) and there's no 100-share contract multiplier.
12. ~~**AI autopilot**~~ ✅ Done Oct 10: rules-based autopilot with guardrails
    and a daily-loss kill switch (see README → Autopilot). Next steps: a
    performance view comparing it to the S&P 500, and trimming positions that
    grow past the per-stock cap.
13. **Own sentiment model (optional):** train a local model so sentiment runs
    free and offline. Scaffolding exists (`news_sentiment/model/`,
    `SENTIMENT_BACKEND=local`) but nothing is trained and PyTorch isn't
    installed. Plan: save every Claude-labelled headline as training data,
    fine-tune DistilBERT on public financial datasets plus those headlines,
    measure agreement with Claude on held-out headlines, then switch via `.env`.

### Optional
14. **Real-time prices:** a paid Massive key (`MASSIVE_API_KEY`) already
    switches quotes and history over; streaming quotes are not built.
15. **Money as integer cents** instead of decimals rounded to cents, before
    adding fees or tax lots.
16. ~~**Ship container logs to Cloud Logging**~~ ✅ Done Oct 24: GKE sends pod logs
    to Cloud Logging.
17. **Remove the old default service account's leftover access** (Artifact Registry
    reader) now that the VM runs as `mahokshahvata-vm`.

## Done Nov 7–8 (Milestone 6: observability and automated deploys)

- **JSON logs:** one structured line per request (method, path, status, latency, commit
  SHA) plus every app warning, so Cloud Logging can filter on fields.
- **Monitoring:** a log-based metric for HTTP 5xx, a dashboard (5xx, load balancer
  requests by class, CPU, memory, restarts) and an email alert that fires on any 5xx and
  recovers about a minute after the last one. `GET /debug/fail` triggers it for the demo.
- **Terraform** (`terraform/`) now describes the cloud infrastructure: Cloud SQL, bucket,
  secrets, IAM, registry, GKE, IPs, monitoring. The existing resources were imported;
  `terraform plan` shows no changes.
- **Deploy pipeline** (`.github/workflows/ci.yml`): every push to `master` runs the tests,
  builds `app:<commit SHA>`, deploys to GKE, checks `/health` reports the new SHA and
  `/ready` returns 200, and runs `kubectl rollout undo` if anything fails. GitHub signs in
  through Workload Identity Federation as `github-deployer`, with no key file.
- **Rollback demonstrated** with two deliberately broken releases (a `/ready` that always
  fails; an image on the wrong port), each rolled back automatically, then reverted.
- Slides, 1-page analysis, video script and evidence in `docs/deploy/`.
- Tharun granted Siddhardha Project IAM Admin, Service Account Admin and Workload Identity
  Pool Admin (Nov 8) to set up the pipeline's identity; consider removing them now.
- Nov 8 fix: a test had a hard-coded Oct 31 session expiry and started failing Nov 1.

## Done Oct 24 (Milestone 5: orchestration)

- **GKE** zonal cluster `mahokshahvata` (2–3 e2-medium nodes running as `mahokshahvata-vm`),
  manifests in `k8s/`, created by `deploy/gke.sh`. Image `v6`.
- **HTTPS** at https://34-8-137-93.sslip.io: global static IP, Google-managed certificate,
  http → 301 → https.
- **Probes:** liveness `/health` (process only), readiness `/ready` (also `SELECT 1` on
  Cloud SQL); the load balancer health check uses `/ready`.
- **Replica safety:** the autopilot scheduler runs in one replica at a time (Postgres
  advisory lock). HPA 2–4 on CPU; PDB `minAvailable: 1`.
- Tested: a deleted pod was replaced and Ready in ~19 s; load took the HPA 2 → 4 and back
  to 2 (`docs/deploy/evidence/`).
- **VM app stopped** at cutover so it can't run a second scheduler against the same
  database. **Tear down after grading:** `./deploy/gke.sh --delete` (~$2.2/day).
- **Old Firebase key deleted** (`8a55d36c…` in `mahokshahvata-ae5f9`), and the VM scanned
  for key files: none left.
- Still to do for the submission: the video (cameras on), the certificate screenshot and the
  OneDrive link (see MILESTONE5.md).

## Done Oct 22 (health check)

- Full check of the code, live site, cloud resources and every page: 160 tests pass,
  all 8 pages and 83 buttons work with no errors, 5 of 5 daily database backups
  succeeded, no user-facing server errors since the last deploy.
- Fixed: the Yahoo Finance news feed was dead (Yahoo retired the address); now uses
  its S&P 500 and Dow feeds. An idle database connection was once cut; added TCP
  keepalives and a safe one-time retry for reads. Deployed as `v5`.
- The last copy of the old Firebase key file was shredded from the VM.

## Done Oct 18 (Milestone 4)

- **Firestore → Cloud SQL** (private IP only), 39 of 39 rows copied with ids kept;
  politician trades moved from SQLite into the same database.
- **Bucket** for the market cache, sentiment history and the new **profile photos**.
- **Secret Manager** for the database passwords and the Anthropic key; no `.env` and
  no key file on the VM (the Firebase Admin key was deleted). Google sign-in checks
  tokens with the project id alone.
- **Dedicated service account** `mahokshahvata-vm` with per-resource roles.
- `v3` deployed; maintenance page during the move.
- **Google sign-in moved to the team's own Firebase project `mahokshahvata`** (`v4`);
  existing Google users land in their same accounts. The old project
  `mahokshahvata-ae5f9` belongs to another account.
- **Oct 22: the last copy of the old Firebase key file was shredded from the VM**
  (from an old Milestone 2 folder in another member's home directory); a full disk scan
  finds no key file. The folder's old code and Oct 1 SQLite file are still there, unused.
- ~~**Open: revoke the old keys.**~~ ✅ Done Oct 24: the one downloadable key `8a55d36c…`
  was deleted by the project's owner; `b663c083…` is a Google-managed key (never
  downloadable, cannot be deleted). Evidence: [deploy/evidence/firebase_key_revocation.txt](deploy/evidence/firebase_key_revocation.txt).
- Still to do for the submission: screenshots, the 2 slides and the video (see MILESTONE4.md).

## Done Oct 17

- **`v2` deployed** to the VM (`sha256:b9e27321…`; roll back with
  `TAG=v1 ./deploy/docker_deploy.sh`): sign-in rate limiting, live page labels
  instead of hardcoded ones, and the autopilot from Oct 10.

## Done since the last update (Sep 24 → Oct 10)

- **Real sign-in** (was demo-only): email/password and Google, profile page,
  sessions, sign-in history.
- **Hosting:** GCP VM with firewall and budgets (Milestone 2), then Docker,
  Artifact Registry and CI (Milestone 3).
- **Firestore** replaced SQLite for accounts and portfolios.
- **Explain this stock**, SEC fundamentals, and a real 90-day price chart
  (the fabricated chart is gone).
- **Related news** no longer shows unrelated headlines.
- **Headline → ticker matching:** "Company (TICKER)" mentions, ~1,000 company
  names, cleaner name parsing (63% → 98% on a live test).
- **One account per email**, with Google sign-in joining an existing account.
- **Fix:** an old Brotli library made every Claude call fail silently;
  `brotli>=1.2` is now required.
- **Tests no longer need the internet** (the momentum test used live prices).

## Suggested order
1. ~~Sign-in rate limiting (item 1)~~ ✅
2. ~~Replace the hardcoded labels (item 6)~~ ✅
3. Portfolio build and multiple portfolios UI (items 7–8): the backend exists.
4. Watchlists and alerts (item 10), then options pricing (11). The own
   sentiment model (13) is independent.
