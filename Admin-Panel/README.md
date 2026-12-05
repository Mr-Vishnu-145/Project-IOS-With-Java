# CalmPulse Admin Panel — Daily Mood & Journal Reflection Log

Standalone React + Vite + Tailwind CSS administration web console connected directly to the existing Java Spring Boot backend (`IOS-Backend/backend`) and PostgreSQL database.

## Architecture & Authentication

- **Separate Frontend Application (`Admin-Panel/`):** Kept completely decoupled from the SwiftUI native app (`IOS-Frontend/`) and Java Spring Boot API (`IOS-Backend/`).
- **HttpOnly Cookie + CSRF Sessions:** Calls `POST /api/auth/login` with `useHttpOnlyCookie: true` (`withCredentials: true`), authenticating via server-set `HttpOnly; SameSite=Lax` JWT cookies (`dmj_access_token` and `dmj_refresh_token`) plus `X-XSRF-TOKEN` double-submit CSRF protection—never storing tokens in `localStorage`.
- **Silent Refresh & Role Enforcement:** Automatically rotates expired access tokens once via `POST /api/auth/refresh`, rejects non-`ADMIN` accounts by revoking the session and routing to `/access-denied`, and enforces `hasRole('ADMIN')` on every backend `/api/admin/**` route.
- **Privacy by Design:** Administrators cannot inspect private journal titles, notes, reflection responses, or individual mood histories. Aggregated analytics suppress small cohorts below `app.privacy.min-analytics-group-size` (default `3`).

## Setup & Running Locally

1. Copy `.env.example` to `.env` if you need a custom backend API URL (never place secrets in `VITE_*` variables).
2. Install dependencies:
   ```bash
   npm install
   ```
3. Run automated tests:
   ```bash
   npm test
   ```
4. Start the Admin Panel dev server (`http://localhost:5174`):
   ```bash
   npm run dev
   ```
5. Build for production:
   ```bash
   npm run build
   ```
