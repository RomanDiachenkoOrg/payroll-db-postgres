# Payroll database (PostgreSQL 16)

A small-company payroll and HR system where **the database is the application**:
schema, business rules, pay-run calculation, workflow, auditing and access control all
live in PostgreSQL. [PostgREST](https://postgrest.org) turns the `api` schema into a REST
API, and a static single-page console (plain HTML + ES modules) is served by nginx.

## Tech stack

| Layer      | Technology |
|------------|------------|
| Database   | PostgreSQL 16, PL/pgSQL, row-level security, pgcrypto, citext |
| Migrations | Flyway 10 (versioned `V__` + repeatable `R__` scripts) |
| API        | PostgREST 12 with JWT issued by `api.login()` |
| Console    | HTML, CSS, vanilla JavaScript modules, nginx 1.27 |
| Tests      | pgTAP + `pg_prove` (in a container) |

## Prerequisites

- Docker Engine 24+ / Docker Desktop 4.x with Docker Compose v2
- (optional) `psql` 16 if you want to connect from the host

## Running

```bash
docker compose up -d
```

This builds the database image, starts PostgreSQL, applies all Flyway migrations
(including demo data), then starts PostgREST and nginx.

| URL | What |
|-----|------|
| http://localhost:8080 | Payroll console |
| http://localhost:8080/api/ | PostgREST API (via nginx) |
| http://localhost:3000 | PostgREST directly (OpenAPI document at `/`) |
| `localhost:5433` | PostgreSQL (`postgres` / `postgres`, database `payroll`) |

Ports and secrets can be changed in a `.env` file (see `.env.example`).
To start over with a fresh database: `docker compose down -v && docker compose up -d`.

## Demo accounts

Password for all accounts: `Passw0rd!`

| Email | Role | Notes |
|-------|------|-------|
| `admin@acme.test` | admin | everything |
| `manager@acme.test` | manager | Daniel Reed, Engineering &ndash; approves Engineering timesheets, reports |
| `employee@acme.test` | employee | Sam Patel, hourly Support Technician &ndash; own profile, timesheets, payslips |

Seed data: 5 departments, 25 employees (salaried and hourly, three leavers), salary history,
weekly timesheets September&ndash;November 2026 in every status, paid pay runs for September and
October 2026 and a draft run for November 2026.

## Screens

| Route | Screen | Roles |
|-------|--------|-------|
| `#/login` | Login (validation, wrong-password message) | all |
| `#/dashboard` | Headcount, last payroll, pending timesheets, next pay date, history chart | all |
| `#/employees` | Search, filter by department/status, sort, paging, deactivate | admin, manager |
| `#/employees/new`, `#/employees/:id/edit` | Create / edit employee | admin |
| `#/employees/:id` | Profile, salary history (add raise), payslips | all (own profile for employees) |
| `#/departments` | Department CRUD | admin |
| `#/timesheets`, `#/timesheets/:id` | Weekly timesheets: enter, submit, approve / reject with reason | all |
| `#/payruns`, `#/payruns/:id` | Create, calculate, review lines, approve, mark paid, CSV | admin (manager read-only) |
| `#/payslips`, `#/payslips/:id` | Payslip breakdown, print view, CSV export | all |
| `#/reports` | Payroll cost by department for a period, CSV | admin, manager |
| `#/settings` | Tax brackets, contribution rates, users | admin |
| `#/audit` | Audit log with filters | admin |

## Database design

Schemas:

- `hr` &ndash; `department`, `employee`, `salary_history`
- `payroll` &ndash; `tax_bracket`, `rate_setting`, `deduction_type`, `employee_deduction`,
  `timesheet`, `timesheet_entry`, `pay_run`, `payslip`
- `audit` &ndash; `audit_log`, written by the `audit.log_change()` trigger
- `auth` &ndash; `app_user`, JWT signing helpers, request-claim helpers
- `api` &ndash; views and RPC functions exposed by PostgREST (the only exposed schema)

Calculation rules (`payroll.calculate_pay_run`):

- Salaried: gross = annual salary in force at period end / 12
- Hourly: gross = rate &times; regular + rate &times; 1.5 &times; overtime; overtime = hours above 40 per week
- Income tax (monthly, progressive): 0&ndash;1000 at 0%, 1000&ndash;4000 at 15%, above 4000 at 25%
- Social contribution 5% of gross, pension 3% of gross for opted-in employees
- Other deductions: fixed amounts per employee (`payroll.employee_deduction`)
- All money rounded half-up to cents, USD

Pay runs move `draft → calculated → approved → paid`; paid runs and their payslips are locked
by triggers. Timesheets move `draft → submitted → approved | rejected`.

Database roles: `authenticator` (PostgREST login), `web_anon`, `payroll_employee`,
`payroll_manager`, `payroll_admin`. The JWT `role` claim selects the role; RLS policies use the
`employee_id` / `department_id` claims.

## Project structure

```
db/
  migrations/      Flyway scripts: V1..V9 schema, V10..V13 seed data, R__ API views/functions
  tests/           pgTAP test files run by pg_prove
docker/
  postgres/        PostgreSQL 16 image with pgTAP
  nginx/           nginx site config (static console + /api proxy)
web/               single-page console (index.html, css/, js/, js/views/)
scripts/           small helper scripts (psql, tests, reset)
docker-compose.yml
```

## Tests

The pgTAP suite runs inside a container against the migrated database:

```bash
docker compose up -d
docker compose --profile test run --rm tests
```

CI (`.github/workflows/ci.yml`) builds the stack, runs the pgTAP suite and a short API smoke test.
