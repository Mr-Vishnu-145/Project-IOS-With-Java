# CalmPulse Admin Panel — Daily Mood & Journal Reflection Log

Standalone React + Vite + Tailwind CSS administration web console connected directly to the existing Java Spring Boot backend (`IOS-Backend/backend`) and PostgreSQL database.

## Architecture & Authentication

- **Separate Frontend Application (`Admin-Panel/`):** Kept completely decoupled from the SwiftUI native app (`IOS-Frontend/`) and Java Spring Boot API (`IOS-Backend/`).
- **Bearer JWT + Refresh Token Sessions:** Calls `POST /api/auth/login` to receive a short-lived HMAC-SHA256 JWT `accessToken` and rotating single-use `refreshToken`, keeping session state scoped to browser `sessionStorage` (never `localStorage`) and attaching `Authorization: Bearer <token>` on Axios requests.
- **Silent Refresh & Role Enforcement:** Automatically rotates expired access tokens once via `POST /api/auth/refresh`, rejects non-`ADMIN` accounts by immediately revoking their token on the backend and routing to `/access-denied`, and enforces `hasRole('ADMIN')` on every backend `/api/admin/**` route.
- **Privacy by Design:** Administrators cannot inspect private journal titles, notes, reflection responses, or individual mood histories. Aggregated analytics suppress small cohorts below `app.privacy.min-analytics-group-size` (default `3`).

## Setup & Running Locally

1. Copy `.env.example` to `.env` if you need a custom backend URL or Vite proxy target (never place secrets in `VITE_*` variables).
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

## Deploying to Vercel

- **Root Directory:** `Admin-Panel`
- **Framework Preset:** `Vite`
- **Install Command:** `npm ci`
- **Build Command:** `npm run build`
- **Output Directory:** `dist`
- **Required Environment Variable:** `VITE_API_BASE_URL=https://project-ios-with-java.onrender.com/api`
- **SPA Routing & Headers:** Configured in `vercel.json` so direct page loads and browser refreshes on `/dashboard`, `/users`, `/login`, etc. rewrite cleanly to `/index.html`.
- **Backend CORS:** On Render, set `APP_CORS_ALLOWED_ORIGINS` to your deployed Vercel origin (e.g. `https://project-ios-with-java-admin-panel.vercel.app`, with no trailing slash or path).
