# CalmPulse Admin Panel — Daily Mood & Journal Reflection Log

Standalone React + Vite + Tailwind CSS administration web console connected directly to the existing Java Spring Boot backend (`IOS-Backend/backend`) and PostgreSQL database.

## Architecture Decisions

- **Separate Frontend Application (`Admin-Panel/`):** Kept completely decoupled from the SwiftUI native app (`IOS-Frontend/`) and Java Spring Boot API (`IOS-Backend/`).
- **Single Backend & Database:** Communicates exclusively over REST with the Spring Boot server (default `http://localhost:8080/api`).
- **Role-Based Access Control:** Authenticates with JWT tokens issued by `POST /api/auth/login` and requires `role === "ADMIN"` on every route, enforced at the backend via Spring Security (`@PreAuthorize("hasRole('ADMIN')")`).
- **Privacy by Design:** Administrators never gain access to private journal titles, entry notes, reflection responses, or individual user mood histories. Aggregated analytics automatically suppress cohort breakdowns when contributor counts fall below `app.privacy.min-analytics-group-size` (default `3`).

## Setup & Running Locally

1. Copy `.env.example` to `.env` if you need a custom backend API URL:
   ```bash
   cp .env.example .env
   ```
2. Install dependencies:
   ```bash
   npm install
   ```
3. Ensure the Spring Boot backend is running on port `8080` with initial admin bootstrap variables (`ADMIN_BOOTSTRAP_EMAIL` and `ADMIN_BOOTSTRAP_PASSWORD` in `.env`) configured if no admin account exists yet.
4. Start the Admin Panel dev server (`http://localhost:5174`):
   ```bash
   npm run dev
   ```
5. Build for production:
   ```bash
   npm run build
   ```
