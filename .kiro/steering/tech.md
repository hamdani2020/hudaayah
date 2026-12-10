# Tech Steering — Hudaayah

## Stack (agreed)
- Mobile: Flutter + Dart (Flutter 3.41.x, Dart 3.11.x). Riverpod (state), GoRouter
  (navigation), Dio (HTTP).
- Backend: Django + Django REST Framework. API prefix `/api/v1/`.
- Database: PostgreSQL.
- Auth: Google Sign-In + Apple Sign-In. Django-managed application session.
- Quran source: Quran Foundation Content API, accessed only from Django.
- Architecture: modular monolith. No microservices/Kubernetes for MVP.
- Runtime: **the backend runs in Docker** (Django + PostgreSQL via Docker Compose).
  Containers are the source of truth for the dev environment — do not require a host venv.
- CI/CD: GitHub Actions. Background jobs (Celery/Redis) only when a real need arises.

## Non-negotiable integration rules (from QF Developer Terms + quickstart)
- QF `client_secret` is **backend-only**. Never ship it in the Flutter bundle.
- Content API auth = OAuth2 **client_credentials**, `scope=content`. No refresh token.
- Access token lifetime ~3600s. Cache it; re-request before expiry; on HTTP 401 clear
  token, re-request once, retry once.
- Every content request sends headers `x-auth-token` and `x-client-id`.
- **Production is approved and is the default for the public app**: auth
  `https://oauth2.quran.foundation`, API `https://apis.quran.foundation`, content path
  `/content/api/v4/...` (`QF_ENV=production`).
- Pre-live (`https://prelive-oauth2.quran.foundation`,
  `https://apis-prelive.quran.foundation`) contains only surahs 1 and 2. Use it for
  local development and tests only.
- Never mix pre-live and production credentials/hosts/tokens. Token and content cache
  keys include `QF_ENV`.
- `content` is a retained grant on this client. If production returns 403, move to the
  granular `content.quran.read`, `content.translations.read`, `content.audio.read` and
  `content.metadata.read` scopes. Request only scopes in use.
- Cache QF content **at most 1 week**. Durable offline requires Content Sync APIs
  (deferred post-MVP), not a homegrown mirror.
- Fonts and Mushaf images MAY be bundled in the app (with attribution + active
  Developer Console account).
- Do NOT use QF content to train/fine-tune ML models. RAG retrieval is distinct but
  stored embeddings that reconstruct content still count as stored QF content.
- TLS 1.2+, encryption at rest, least-privilege, secret rotation.
- Report suspected breaches to QF within 24 hours.

## Backend conventions
- Settings split: `config/settings/{base,development,production}.py`.
- All QF access goes through a single `QuranFoundationClient` adapter in
  `apps/quran_content/`. No other module calls QF directly.
- Server is the source of truth for grading, XP, streak, completion.
- Use DB transactions for lesson completion + reward updates. Make rewards idempotent.
- Enforce object-level ownership on every user-owned endpoint.
- Never log tokens, secrets, or raw provider errors. Use stable error codes + request IDs.

## Docker / local runtime (backend)
- Backend + Postgres run via `docker compose` (Compose v2 syntax, no hyphen). Files live
  at `backend/Dockerfile` and `docker-compose.yml` (repo root or `backend/`).
- Services: `web` (Django/DRF) and `db` (`postgres:16`). Add `redis`/`worker` only when a
  real need arises — not for MVP.
- Dev loop: `docker compose up --build`; app on `http://localhost:8000`,
  Django settings `config.settings.development`.
- Run management commands inside the container:
  `docker compose exec web python manage.py migrate` /
  `... createsuperuser` / `... test`.
- Secrets come from env (`.env`, **gitignored**) injected via Compose `env_file` — never
  baked into the image. Postgres data persists in a named volume.
- `DATABASE_URL`/DB host inside Compose is the service name `db`, not `localhost`.
- Pin Python in the Dockerfile; dependencies from `backend/requirements/*.txt`.
  No host venv is required — the container is the environment.

## Mobile conventions
- Feature-first folders under `lib/features/`. API calls behind repositories/services.
- Widgets stay presentational; no progression/scoring logic in widgets.
- Store session tokens in platform-secure storage.
- Arabic text: RTL, correct diacritics, bundled Quran font (e.g. KFGQPC Uthmanic Hafs).
  Never auto-translate Quran Arabic.

## Local toolchain (verified 2026-10-24)
Python 3.13.7, pip 25.2, Flutter 3.41.9, Dart 3.11.5, Node 24.11.1, git 2.50.1.
Backend Django + PostgreSQL run in **Docker** (Docker Desktop / Compose v2) — Python/pip
on the host are only needed for incidental tooling, not for running the app. Flutter/Dart
run on the host as usual. Django is not yet installed — pin it in `backend/requirements`
and build it into the backend image.
