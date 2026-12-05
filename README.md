# Daily Mood & Journal Reflection Log

A privacy-first journaling ecosystem consisting of a native SwiftUI iOS application, a Java Spring Boot + PostgreSQL backend, and a dedicated React Administration Panel.

## Project Structure

- `IOS-Frontend/` — Native Swift / SwiftUI MVVM iOS app with account authentication (`Welcome`, `Login`, `Signup`, `Forgot Password`, `Reset Password`), Keychain credential storage, native `LocalAuthentication` Face ID unlock, App Switcher blur, journaling, mood tracking, streaks, memories, reflection prompts, and Calm Corner.
- `IOS-Backend/` — Java 21 + Spring Boot 3 REST API backed by PostgreSQL (Neon), Flyway-style SQL migrations (`V2`, `V3`, `V4`), Spring Security RBAC, BCrypt hashing, HMAC-SHA256 JWT access tokens, single-use rotating refresh tokens, optional HttpOnly cookie + CSRF browser auth, rate limiting, and optional SMTP password recovery.
- `Admin-Panel/` — Standalone React + Vite + Tailwind CSS + Recharts administrative console using Axios with `Authorization: Bearer <jwt>` tokens, `sessionStorage` session scoping, and silent `/api/auth/refresh` token rotation.
- `.env.example` — Environment template (copy to `.env`; never commit `.env`).

## Security, Authentication & Privacy Highlights

- **Shared Authentication Endpoints (`/api/auth`):**
  - `POST /api/auth/signup` & `/api/auth/register` — Forces `Role.USER`, validates password strength (min 8 chars, upper, lower, digit), hashes with BCrypt, issues JWT + rotating refresh token.
  - `POST /api/auth/login` — Verifies credentials generically without account enumeration, supports Bearer JWT (iOS) or `useHttpOnlyCookie: true` + CSRF double-submit cookies (Admin Panel).
  - `POST /api/auth/refresh` — Single-use refresh token rotation with replay-attack session revocation.
  - `POST /api/auth/logout` — Blacklists access JWT `jti`, revokes refresh token(s), and clears browser cookies.
  - `POST /api/auth/forgot-password` & `/api/auth/reset-password` — Generates time-limited single-use SHA-256 hashed reset tokens, sends email via configured SMTP (`JavaMailSender`), and revokes existing refresh sessions on reset.
  - `GET /api/auth/me` & `GET /api/auth/csrf`
- **Role & Ownership Enforcement:** Every `/api/admin/**` route requires `hasRole('ADMIN')`. Journal entries and reflection responses are isolated per `owner_user_id`.
- **iOS Face ID & Keychain Trade-offs:**
  - Access/refresh tokens are saved in Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), never in `UserDefaults`.
  - When Face ID Session Unlock is enabled, the unlock refresh credential is protected with `.biometryCurrentSet` (`SecAccessControlCreateWithFlags`), so adding/removing Face ID faces invalidates the credential and safely falls back to password sign-in.
  - Background refresh is intentionally avoided while Face ID locked; refreshing happens only after successful biometric or password verification.

## Configuration

Copy `.env.example` to `.env` before starting `IOS-Backend/backend`:

```env
SPRING_DATASOURCE_URL=jdbc:postgresql://<host>/neondb?sslmode=require&channelBinding=require
SPRING_DATASOURCE_USERNAME=neondb_owner
SPRING_DATASOURCE_PASSWORD=<your_db_password>
APP_JWT_SECRET=<at-least-32-character-random-secret>

# Optional initial admin bootstrap (set min 10-char password for first boot)
ADMIN_BOOTSTRAP_EMAIL=admin@yourdomain.com
ADMIN_BOOTSTRAP_NAME=Platform Administrator
ADMIN_BOOTSTRAP_PASSWORD=<strong-admin-password>

# Optional SMTP configuration for Forgot/Reset Password emails
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USERNAME=<smtp-user>
SMTP_PASSWORD=<smtp-password>
APP_MAIL_FROM=no-reply@yourdomain.com
```

If `APP_COOKIE_SECURE=true` is used, ensure HTTPS terminates cleanly in production.

## Running & Testing Each Component

### 1. Java Spring Boot Backend (`IOS-Backend/backend`)
- Run all automated backend tests (H2 PostgreSQL-compatible test DB):
  ```bash
  mvn test
  ```
- Start the server with PostgreSQL:
  ```bash
  mvn spring-boot:run
  ```

### 2. React Admin Panel (`Admin-Panel`)
- Install dependencies, run tests, and build:
  ```bash
  npm install
  npm test
  npm run build
  ```
- Start local dev server (`http://localhost:5174`):
  ```bash
  npm run dev
  ```

### 3. Native iOS App (`IOS-Frontend`) — macOS + Xcode
1. Open `IOS-Frontend/DailyMoodJournal.xcodeproj` in Xcode 15+.
2. Verify `AppConfiguration.apiBaseURL` points to your backend URL (e.g., `http://localhost:8080/api/entries` for local simulator testing or your HTTPS Render URL).
3. To test **Face ID** in iOS Simulator: select **Features -> Face ID -> Enrolled**, then trigger **Matching Face** or **Non-matching Face** during biometric prompts. Verify physical device behavior separately on a Face ID-capable iPhone (because Simulator Secure Enclave semantics differ from hardware).
4. Run unit tests (`Cmd+U`) or via `xcodebuild test`.
