# Daily Mood & Journal Reflection Log

A privacy-first journaling ecosystem consisting of a native SwiftUI iOS application, a Java Spring Boot + PostgreSQL backend, and a dedicated React Administration Panel.

## Project Structure

- `IOS-Frontend/` — Native Swift / SwiftUI user application for journaling, mood tracking, streaks, memories, reflection prompts, and Calm Corner.
- `IOS-Backend/` — Java 21 + Spring Boot 3 REST API backed by PostgreSQL (Neon), Flyway-style SQL migrations, Spring Security RBAC, and stateless HMAC-SHA256 JWT authentication.
- `Admin-Panel/` — Standalone React + Vite + Tailwind CSS + Recharts administrative console for managing users, reflection prompts, Calm Corner exercises, privacy-preserving analytics, global defaults, and immutable audit logs.
- `.env.example` — Environment template (copy to `.env`; never commit `.env`).

## Security & Privacy Highlights

- **Admin & User Role Separation:** Public registration (`POST /api/auth/register`) always assigns `Role.USER`. Admin routes (`/api/admin/**`) enforce `hasRole('ADMIN')` via Spring Security + method security.
- **No Unrestricted Private Access:** Administrators can view account metadata, system health, and aggregate metrics, but cannot read private journal titles, notes, reflection responses, or individual user mood histories.
- **Small-Group Anonymity Threshold:** Aggregate mood/category breakdowns are automatically suppressed when contributor counts fall below `APP_MIN_ANALYTICS_GROUP_SIZE` (default `3`).
- **Immutable Audit Logs:** Admin moderation, content, and settings changes are recorded in `audit_logs`; mutating or deleting audit records is denied for all roles.

## Initial Admin Account Bootstrap

Configure the following variables in `.env` before starting `IOS-Backend/backend` for the first time (never commit real credentials):

```env
APP_JWT_SECRET=replace_with_at_least_32_char_random_secret_key
ADMIN_BOOTSTRAP_EMAIL=admin@yourdomain.com
ADMIN_BOOTSTRAP_NAME=Platform Administrator
ADMIN_BOOTSTRAP_PASSWORD=replace_with_a_strong_password
```

If an account with `ADMIN_BOOTSTRAP_EMAIL` does not yet exist in `app_users`, `AdminBootstrapRunner` seeds it securely with BCrypt hashing at startup.

## Quick Verification Commands

- **Backend Tests (`IOS-Backend/backend`):** `mvn test`
- **Admin Panel Dev (`Admin-Panel`):** `npm install` then `npm run dev` (`http://localhost:5174`)
- **Admin Panel Build (`Admin-Panel`):** `npm run build`
