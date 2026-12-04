# ROCCO Integrated MVP

ROCCO — The Intelligence Within OKU. This is an integrated, runnable MVP foundation, not a production-certified finished service and not a prebuilt APK.

## Included and implemented
- Flutter Android client with automatic Arabic/English device-locale selection and RTL/LTR behavior.
- Express/TypeScript API, PostgreSQL + Prisma schema.
- Email/password registration and login, bcrypt password hashing, JWT sessions.
- User-scoped project CRUD and project chat history.
- Chat endpoint with optional OpenAI-compatible provider adapter configured by environment variables.
- Copyright/event record API with per-account ownership.
- Docker Compose for PostgreSQL and API.

## Run backend locally
1. Install Node.js 22+ and Docker.
2. `cd backend && cp .env.example .env`
3. Set a unique `JWT_SECRET` in `.env`.
4. Start PostgreSQL: `docker compose up -d db` from project root.
5. In `backend`: `npm install`, `npx prisma generate`, `npx prisma db push`, `npm run dev`.
6. API health: `http://localhost:3000/health`.

Or run both services with Docker from root after copying `backend/.env.example` to `backend/.env`: `docker compose up --build`.

## Run Android client
1. Install Flutter stable and Android SDK.
2. `cd mobile_app && flutter pub get`.
3. `flutter run --dart-define=ROCCO_API=http://10.0.2.2:3000` for Android emulator. For a physical phone, use your development computer's LAN IP instead of `10.0.2.2`.

## AI provider
Set `AI_BASE_URL`, `AI_API_KEY`, and `AI_MODEL` in `backend/.env`. The API expects an OpenAI-compatible `/chat/completions` endpoint. Never put provider secrets in Flutter or commit `.env`.

## Not yet connected / not represented as complete
Voice cloning/TTS, speech recognition, music analysis, object storage, push notifications, OKU private APIs, cloud deployment, creator verification, billing, full project studios, legal evidence export, production migrations, rate limiting, refresh-token rotation, automated end-to-end tests, security audit, and signed APK release. These need provider accounts, API contracts, credentials, implementation, and testing. No fake connected buttons are included.

## Security and legal notes
- Every project/message/record query is scoped by authenticated owner ID.
- Change all development secrets/passwords before deployment; use HTTPS, managed secrets, backups, rate limits, audit logging, and a security review.
- Copyright records are organizational timestamps and notes, not legal registration or proof of ownership by themselves.
- Do not use real personal data in development.
