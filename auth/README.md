# Auth — Google Sign-In via Firebase

**Goal:** verify who a user is via their Google account, and make sure each user only ever sees their own portfolios — using Firebase instead of raw Google Cloud OAuth, to avoid Google's brand verification requirement.

**Files in this folder:**
- `firebase_auth.py` — verifies a Firebase ID token (plus the local demo token)
- `passwords.py` — email/password hashing and session tokens

The Firebase project is **`mahokshahvata`**, owned by the team's Google account. It is used for Google sign-in only: no data lives in Firebase (accounts and portfolios are in Cloud SQL, `db/migrations/001_initial.sql`). Through Milestone 4's move the app used an older project, `mahokshahvata-ae5f9`, whose Firestore still holds the Milestone 3 copy of the data.

---

## Why Firebase instead of raw Google Cloud OAuth
Google's OAuth "brand verification" only applies once an app is published to Production for the general public. Firebase sidesteps this for a typical student/small project: enabling Google as a sign-in provider inside Firebase auto-configures everything without hitting that manual verification wall — no domain, no company registration needed.

## How the flow works
1. `frontend/login.html` loads the **Firebase JS SDK** and shows Google's sign-in popup ("Continue with Google")
2. Firebase handles the Google OAuth exchange and hands the page an ID token (a JWT that expires after an hour)
3. The page posts it to **`POST /auth/google`**; the server verifies it with `verify_firebase_token()`, creates the user on their first sign-in, records a `login` row in `auth_events`, and returns one of our own session tokens (30 days), exactly like `/auth/login` does
4. From then on the browser sends `Authorization: Bearer <session token>`; Firebase isn't involved again until the next sign-in

## One account per email
- Registering, or changing a profile email, to an address any account already uses → 409 (the message says when that account uses Google)
- A first Google sign-in whose email already has an account signs into it, if Google has verified the email (otherwise 409). Linking makes it a Google account: the password is turned off and its other browsers are signed out, because the email was never verified when the password was set, so someone could otherwise register a victim's email first and keep a way in
- Signing in with a password on a Google account → 400 "This account signs in with Google"
5. Logout deletes the session and records a `logout` row

Swapping the short-lived Firebase token for our session means the page needs no token-refresh logic, and every sign-in and sign-out passes through the server, so it can be recorded.

## Setup (already done for `mahokshahvata`; repeat only for a new project)
1. **console.firebase.google.com → Create a project** (skip Google Analytics)
2. **Build → Authentication → Get started → Sign-in method → Google → Enable**, pick a support email, **Save**
3. **Authentication → Settings → Authorized domains**: add every address the site is served from (the site's current address, for example `34-1-2-3.sslip.io`; `localhost` is there by default)
4. **Project settings → Your apps → Web (`</>`)**: register an app and copy `apiKey`, `authDomain`, `projectId`, `appId` into `FIREBASE_CONFIG` in `frontend/login.html`. These are public by design.
5. That's all the server needs: checking an ID token uses only the project id (`FIREBASE_PROJECT_ID`) and Google's public signing keys, so there is **no service-account key file**. (Through Milestone 3 a Firebase Admin key was used for Firestore; it was deleted from the VM after the data moved to Cloud SQL, and revoked in Google Cloud on Oct 24, 2026.)

## Checks
- No `Authorization` header → 401; an invalid token → 401
- A forged or expired Firebase token at `/auth/google` → 401, recorded as `login_failed`
- Each user only sees their own portfolios; another user's portfolio by id → 403
- `tests/test_accounts.py` covers the Google exchange and the `auth_events` rows (with the token check stubbed); the real token path was verified against the live site with a Firebase custom-token sign-in
