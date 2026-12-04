# Daily Mood & Journal Reflection Log — Java + PostgreSQL Edition

A complete full-stack version of **Daily Mood & Journal Reflection Log** featuring:

1. **Java 21 + Spring Boot + PostgreSQL Backend (`backend/`)**: REST API with validation, JPA persistence in PostgreSQL (Neon), combined search/filtering, sorting, and live dashboard statistics.
2. **Interactive Web Frontend (`backend/src/main/resources/static/index.html`)**: Same iPhone-styled UI (Dashboard, Journal List, Detail, Create/Edit Editor, Search & Filters, Settings & App Lock) connected live to the Java + PostgreSQL REST API at `http://localhost:8080`.
3. **Native SwiftUI iOS Frontend (`ios-app/`)**: Same Swift/SwiftUI/MVVM iPhone app wired to the Java + PostgreSQL REST API via `URLSession` (`RemoteJournalRepository`).
4. **PostgreSQL Database Scripts (`database/`)**: Ready-to-run SQL schema for PostgreSQL / Neon.

---

## Quick Start (Windows / macOS)

### 1. Configure PostgreSQL (Neon)
Copy [`.env.example`](../.env.example) to `.env` in the repository root and set `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME`, and `SPRING_DATASOURCE_PASSWORD`.
The backend reads these settings via `backend/src/main/resources/application.properties` (and `spring.config.import`), and automatically creates/updates the `journal_entries` table using `spring.jpa.hibernate.ddl-auto=update` (or you can manually run [`database/schema.sql`](database/schema.sql)).

### 2. Run the Java Backend & Web UI
```powershell
cd "backend"
$env:JAVA_HOME = "C:\Program Files\Java\jdk-21"
mvn spring-boot:run
```
Then open **`http://localhost:8080`** in your browser!

### 3. Run Backend Automated Tests
```powershell
cd "backend"
$env:JAVA_HOME = "C:\Program Files\Java\jdk-21"
mvn test
```

### 4. Open the SwiftUI iOS Client (macOS + Xcode)
Open `../IOS-Frontend/DailyMoodJournal.xcodeproj` in Xcode on macOS (currently configured in `AppConfiguration.swift` for `https://project-ios-with-java.onrender.com/api/entries`; switch to `http://localhost:8080/api/entries` for local testing) and press `Cmd + R` in an iPhone Simulator.
