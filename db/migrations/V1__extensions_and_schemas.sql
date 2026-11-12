-- Base extensions and schema layout.
--
--   hr       people and organisation (departments, employees, salary history)
--   payroll  timesheets, pay runs, payslips, tax configuration
--   audit    change log written by triggers
--   auth     application users and JWT helpers
--   api      the only schema exposed through PostgREST (views + RPC functions)

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;

CREATE SCHEMA hr;
CREATE SCHEMA payroll;
CREATE SCHEMA audit;
CREATE SCHEMA auth;
CREATE SCHEMA api;

COMMENT ON SCHEMA hr IS 'Departments, employees and salary history';
COMMENT ON SCHEMA payroll IS 'Timesheets, pay runs, payslips and tax configuration';
COMMENT ON SCHEMA audit IS 'Row-level change log';
COMMENT ON SCHEMA auth IS 'Application users, roles and token signing';
COMMENT ON SCHEMA api IS 'Public API surface exposed by PostgREST';

-- Generic "touch updated_at" trigger used by most tables.
CREATE FUNCTION public.set_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;
