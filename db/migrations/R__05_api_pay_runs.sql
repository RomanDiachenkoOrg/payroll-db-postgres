-- Pay run endpoints. All mutations are admin-only and delegate to payroll.*.

CREATE OR REPLACE FUNCTION api.create_pay_run(period_start date, period_end date, pay_date date,
                                              notes text DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_id integer;
BEGIN
    PERFORM auth.require_role('admin');

    IF create_pay_run.period_start IS NULL OR create_pay_run.period_end IS NULL OR create_pay_run.pay_date IS NULL THEN
        RAISE EXCEPTION 'Period start, period end and pay date are required' USING ERRCODE = 'not_null_violation';
    END IF;
    IF create_pay_run.period_end < create_pay_run.period_start THEN
        RAISE EXCEPTION 'Period end must be on or after period start' USING ERRCODE = 'check_violation';
    END IF;
    IF create_pay_run.pay_date < create_pay_run.period_start THEN
        RAISE EXCEPTION 'Pay date cannot be before the period starts' USING ERRCODE = 'check_violation';
    END IF;

    INSERT INTO payroll.pay_run (period_start, period_end, pay_date, notes, created_by)
    VALUES (create_pay_run.period_start, create_pay_run.period_end, create_pay_run.pay_date,
            nullif(btrim(create_pay_run.notes), ''), audit.current_actor())
    RETURNING id INTO v_id;

    RETURN v_id;
EXCEPTION
    WHEN exclusion_violation THEN
        RAISE EXCEPTION 'The period overlaps an existing pay run' USING ERRCODE = 'exclusion_violation';
END;
$$;

CREATE OR REPLACE FUNCTION api.calculate_pay_run(id integer) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_count integer;
BEGIN
    PERFORM auth.require_role('admin');
    v_count := payroll.calculate_pay_run(calculate_pay_run.id);
    RETURN json_build_object('pay_run_id', calculate_pay_run.id, 'payslips', v_count);
END;
$$;

CREATE OR REPLACE FUNCTION api.approve_pay_run(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');
    PERFORM payroll.approve_pay_run(approve_pay_run.id);
END;
$$;

CREATE OR REPLACE FUNCTION api.mark_pay_run_paid(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');
    PERFORM payroll.mark_pay_run_paid(mark_pay_run_paid.id);
END;
$$;

CREATE OR REPLACE FUNCTION api.delete_pay_run(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');
    DELETE FROM payroll.pay_run r WHERE r.id = delete_pay_run.id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pay run % does not exist', delete_pay_run.id USING ERRCODE = 'no_data_found';
    END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION api.create_pay_run(date, date, date, text), api.calculate_pay_run(integer),
                           api.approve_pay_run(integer), api.mark_pay_run_paid(integer), api.delete_pay_run(integer)
    FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.create_pay_run(date, date, date, text), api.calculate_pay_run(integer),
                          api.approve_pay_run(integer), api.mark_pay_run_paid(integer), api.delete_pay_run(integer)
    TO payroll_admin;
