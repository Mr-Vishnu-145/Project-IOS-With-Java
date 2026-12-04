# Daily Mood & Journal Reflection Log — Java + MySQL Edition

A complete full-stack version of **Daily Mood & Journal Reflection Log** featuring:

1. **Java 21 + Spring Boot + MySQL Backend (`backend/`)**: REST API with validation, JPA persistence in MySQL, combined search/filtering, sorting, and live dashboard statistics.
2. **Interactive Web Frontend (`backend/src/main/resources/static/index.html`)**: Same iPhone-styled UI (Dashboard, Journal List, Detail, Create/Edit Editor, Search & Filters, Settings & App Lock) connected live to the Java + MySQL REST API at `http://localhost:8080`.
3. **Native SwiftUI iOS Frontend (`ios-app/`)**: Same Swift/SwiftUI/MVVM iPhone app wired to the Java + MySQL REST API via `URLSession` (`RemoteJournalRepository`).
4. **MySQL Database Scripts (`database/`)**: Ready-to-run SQL schema for MySQL 8.0 / MySQL Workbench.

---

## Quick Start (Windows / macOS)

### 1. Configure MySQL
Open **MySQL Workbench** (or `mysql` CLI) and ensure MySQL Server is running on port `3306`.
Run [`database/schema.sql`](database/schema.sql) (or let Spring Boot auto-create the database and table using `createDatabaseIfNotExist=true` and `spring.jpa.hibernate.ddl-auto=update`).

Update your MySQL username/password if needed in:
`backend/src/main/resources/application.properties`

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
Open `ios-app/DailyMoodJournal.xcodeproj` in Xcode on macOS, ensure the Java backend is running on `http://localhost:8080`, and press `Cmd + R` in an iPhone Simulator.
