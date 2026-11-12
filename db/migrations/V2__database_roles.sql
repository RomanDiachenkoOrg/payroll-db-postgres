-- Database roles used by PostgREST.
--
-- authenticator     connection role used by PostgREST; switches to one of the roles below
-- web_anon          unauthenticated requests (can only call api.login)
-- payroll_employee  regular employee
-- payroll_manager   department manager
-- payroll_admin     payroll / HR administrator
--
-- Roles are cluster-wide, so creation is guarded to keep the migration re-runnable
-- against a fresh database on an existing cluster.

DO $$
DECLARE
    r text;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator') THEN
        CREATE ROLE authenticator LOGIN NOINHERIT;
    END IF;

    FOREACH r IN ARRAY ARRAY['web_anon', 'payroll_employee', 'payroll_manager', 'payroll_admin'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', r);
        END IF;
    END LOOP;
END;
$$;

ALTER ROLE authenticator WITH PASSWORD '${authenticator_password}';

GRANT web_anon, payroll_employee, payroll_manager, payroll_admin TO authenticator;
