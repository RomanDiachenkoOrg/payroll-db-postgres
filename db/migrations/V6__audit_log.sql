-- Audit trail: every insert/update/delete on business tables is recorded
-- with the acting user (taken from the request JWT when available).

CREATE TABLE audit.audit_log (
    id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    occurred_at    timestamptz NOT NULL DEFAULT clock_timestamp(),
    actor          text        NOT NULL,
    db_role        text        NOT NULL,
    action         varchar(10) NOT NULL,
    table_name     text        NOT NULL,
    record_id      text,
    old_data       jsonb,
    new_data       jsonb,
    changed_fields text[],
    CONSTRAINT audit_log_action_chk CHECK (action IN ('INSERT', 'UPDATE', 'DELETE'))
);

CREATE INDEX audit_log_occurred_idx ON audit.audit_log (occurred_at DESC);
CREATE INDEX audit_log_table_record_idx ON audit.audit_log (table_name, record_id);
CREATE INDEX audit_log_actor_idx ON audit.audit_log (actor);

CREATE FUNCTION audit.current_actor() RETURNS text
LANGUAGE sql STABLE AS $$
    SELECT coalesce(auth.claims() ->> 'email', session_user::text);
$$;

CREATE FUNCTION audit.log_change() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_old     jsonb;
    v_new     jsonb;
    v_changed text[];
    v_role    text := nullif(current_setting('role', true), 'none');
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        v_old := to_jsonb(OLD) - 'password_hash';
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        v_new := to_jsonb(NEW) - 'password_hash';
    END IF;

    IF TG_OP = 'UPDATE' THEN
        SELECT array_agg(n.key ORDER BY n.key)
          INTO v_changed
          FROM jsonb_each(v_new) n
         WHERE n.key NOT IN ('updated_at')
           AND n.value IS DISTINCT FROM v_old -> n.key;

        -- nothing relevant changed (e.g. only updated_at was touched)
        IF v_changed IS NULL THEN
            RETURN NULL;
        END IF;
    END IF;

    INSERT INTO audit.audit_log (actor, db_role, action, table_name, record_id, old_data, new_data, changed_fields)
    VALUES (audit.current_actor(),
            coalesce(v_role, session_user::text),
            TG_OP,
            TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME,
            coalesce(v_new, v_old) ->> coalesce(TG_ARGV[0], 'id'),
            v_old,
            v_new,
            v_changed);
    RETURN NULL;
END;
$$;

CREATE TRIGGER audit_department AFTER INSERT OR UPDATE OR DELETE ON hr.department
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_employee AFTER INSERT OR UPDATE OR DELETE ON hr.employee
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_salary_history AFTER INSERT OR UPDATE OR DELETE ON hr.salary_history
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_tax_bracket AFTER INSERT OR UPDATE OR DELETE ON payroll.tax_bracket
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_rate_setting AFTER INSERT OR UPDATE OR DELETE ON payroll.rate_setting
    FOR EACH ROW EXECUTE FUNCTION audit.log_change('code');
CREATE TRIGGER audit_employee_deduction AFTER INSERT OR UPDATE OR DELETE ON payroll.employee_deduction
    FOR EACH ROW EXECUTE FUNCTION audit.log_change('employee_id');
CREATE TRIGGER audit_timesheet AFTER INSERT OR UPDATE OR DELETE ON payroll.timesheet
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_pay_run AFTER INSERT OR UPDATE OR DELETE ON payroll.pay_run
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
CREATE TRIGGER audit_app_user AFTER INSERT OR UPDATE OR DELETE ON auth.app_user
    FOR EACH ROW EXECUTE FUNCTION audit.log_change();
