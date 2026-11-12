-- Timesheet endpoints: save (create/update), submit, approve, reject, delete.

-- True when the current user may decide on timesheets of the given employee.
CREATE OR REPLACE FUNCTION payroll.can_review_timesheet(p_employee_id integer) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
    SELECT CASE auth.user_role()
               WHEN 'admin' THEN true
               WHEN 'manager' THEN EXISTS (SELECT 1 FROM hr.employee e
                                            WHERE e.id = p_employee_id
                                              AND e.department_id = auth.department_id())
               ELSE false
           END;
$$;

CREATE OR REPLACE FUNCTION api.save_timesheet(employee_id integer, week_start date, hours numeric[],
                                              notes text DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_id     integer;
    v_status payroll.timesheet_status;
    v_emp    hr.employee%ROWTYPE;
    i        integer;
BEGIN
    IF NOT (auth.is_admin() OR save_timesheet.employee_id = auth.employee_id()) THEN
        RAISE EXCEPTION 'You can only enter your own timesheets' USING ERRCODE = 'insufficient_privilege';
    END IF;

    SELECT * INTO v_emp FROM hr.employee e WHERE e.id = save_timesheet.employee_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Employee % does not exist', save_timesheet.employee_id USING ERRCODE = 'no_data_found';
    END IF;
    IF v_emp.status <> 'active' THEN
        RAISE EXCEPTION 'Timesheets cannot be entered for an inactive employee' USING ERRCODE = 'check_violation';
    END IF;
    IF save_timesheet.week_start IS NULL OR extract(isodow FROM save_timesheet.week_start) <> 1 THEN
        RAISE EXCEPTION 'Week must start on a Monday' USING ERRCODE = 'check_violation';
    END IF;
    IF save_timesheet.week_start + 6 < v_emp.hire_date THEN
        RAISE EXCEPTION 'Week ends before the employee''s hire date' USING ERRCODE = 'check_violation';
    END IF;
    IF save_timesheet.hours IS NULL OR cardinality(save_timesheet.hours) <> 7 THEN
        RAISE EXCEPTION 'Exactly 7 daily values are required' USING ERRCODE = 'check_violation';
    END IF;
    FOR i IN 1..7 LOOP
        IF save_timesheet.hours[i] IS NULL OR save_timesheet.hours[i] < 0 OR save_timesheet.hours[i] > 24 THEN
            RAISE EXCEPTION 'Hours must be between 0 and 24 (day %)', i USING ERRCODE = 'check_violation';
        END IF;
    END LOOP;

    SELECT t.id, t.status INTO v_id, v_status
      FROM payroll.timesheet t
     WHERE t.employee_id = save_timesheet.employee_id
       AND t.week_start = save_timesheet.week_start
       FOR UPDATE;

    IF v_id IS NULL THEN
        INSERT INTO payroll.timesheet (employee_id, week_start, notes)
        VALUES (save_timesheet.employee_id, save_timesheet.week_start, nullif(btrim(save_timesheet.notes), ''))
        RETURNING id INTO v_id;
    ELSIF v_status IN ('draft', 'rejected') THEN
        UPDATE payroll.timesheet t
           SET status = 'draft',
               notes = nullif(btrim(save_timesheet.notes), '')
         WHERE t.id = v_id;
    ELSE
        RAISE EXCEPTION 'This timesheet is % and can no longer be edited', v_status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    INSERT INTO payroll.timesheet_entry (timesheet_id, day_index, hours)
    SELECT v_id, g.i - 1, save_timesheet.hours[g.i]
      FROM generate_series(1, 7) AS g(i)
    ON CONFLICT (timesheet_id, day_index) DO UPDATE SET hours = EXCLUDED.hours;

    RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION api.submit_timesheet(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_ts payroll.timesheet%ROWTYPE;
BEGIN
    SELECT * INTO v_ts FROM payroll.timesheet t WHERE t.id = submit_timesheet.id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Timesheet % does not exist', submit_timesheet.id USING ERRCODE = 'no_data_found';
    END IF;
    IF NOT (auth.is_admin() OR v_ts.employee_id = auth.employee_id()) THEN
        RAISE EXCEPTION 'You can only submit your own timesheets' USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF v_ts.status NOT IN ('draft', 'rejected') THEN
        RAISE EXCEPTION 'Only draft or rejected timesheets can be submitted' USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM payroll.timesheet_entry te WHERE te.timesheet_id = v_ts.id AND te.hours > 0) THEN
        RAISE EXCEPTION 'Cannot submit an empty timesheet' USING ERRCODE = 'check_violation';
    END IF;

    UPDATE payroll.timesheet t
       SET status = 'submitted', submitted_at = now(), decided_at = NULL, decided_by = NULL
     WHERE t.id = v_ts.id;
END;
$$;

CREATE OR REPLACE FUNCTION api.approve_timesheet(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_ts payroll.timesheet%ROWTYPE;
BEGIN
    SELECT * INTO v_ts FROM payroll.timesheet t WHERE t.id = approve_timesheet.id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Timesheet % does not exist', approve_timesheet.id USING ERRCODE = 'no_data_found';
    END IF;
    IF NOT payroll.can_review_timesheet(v_ts.employee_id) THEN
        RAISE EXCEPTION 'You are not allowed to approve this timesheet' USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF v_ts.employee_id = auth.employee_id() THEN
        RAISE EXCEPTION 'You cannot approve your own timesheet' USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF v_ts.status <> 'submitted' THEN
        RAISE EXCEPTION 'Only submitted timesheets can be approved' USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    UPDATE payroll.timesheet t
       SET status = 'approved', decided_at = now(), decided_by = audit.current_actor()
     WHERE t.id = v_ts.id;
END;
$$;

CREATE OR REPLACE FUNCTION api.reject_timesheet(id integer, reason text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_ts payroll.timesheet%ROWTYPE;
BEGIN
    SELECT * INTO v_ts FROM payroll.timesheet t WHERE t.id = reject_timesheet.id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Timesheet % does not exist', reject_timesheet.id USING ERRCODE = 'no_data_found';
    END IF;
    IF NOT payroll.can_review_timesheet(v_ts.employee_id) THEN
        RAISE EXCEPTION 'You are not allowed to reject this timesheet' USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF v_ts.status <> 'submitted' THEN
        RAISE EXCEPTION 'Only submitted timesheets can be rejected' USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;
    IF coalesce(btrim(reject_timesheet.reason), '') = '' THEN
        RAISE EXCEPTION 'A reason is required when rejecting a timesheet' USING ERRCODE = 'check_violation';
    END IF;

    UPDATE payroll.timesheet t
       SET status = 'rejected',
           reject_reason = btrim(reject_timesheet.reason),
           decided_at = now(),
           decided_by = audit.current_actor()
     WHERE t.id = v_ts.id;
END;
$$;

CREATE OR REPLACE FUNCTION api.delete_timesheet(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_ts payroll.timesheet%ROWTYPE;
BEGIN
    SELECT * INTO v_ts FROM payroll.timesheet t WHERE t.id = delete_timesheet.id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Timesheet % does not exist', delete_timesheet.id USING ERRCODE = 'no_data_found';
    END IF;
    IF NOT (auth.is_admin() OR v_ts.employee_id = auth.employee_id()) THEN
        RAISE EXCEPTION 'You can only delete your own timesheets' USING ERRCODE = 'insufficient_privilege';
    END IF;
    DELETE FROM payroll.timesheet t WHERE t.id = v_ts.id;
END;
$$;

REVOKE EXECUTE ON FUNCTION payroll.can_review_timesheet(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION payroll.can_review_timesheet(integer) TO payroll_manager, payroll_admin;

REVOKE EXECUTE ON FUNCTION api.save_timesheet(integer, date, numeric[], text), api.submit_timesheet(integer),
                           api.approve_timesheet(integer), api.reject_timesheet(integer, text),
                           api.delete_timesheet(integer)
    FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.save_timesheet(integer, date, numeric[], text), api.submit_timesheet(integer),
                          api.delete_timesheet(integer)
    TO payroll_employee, payroll_manager, payroll_admin;
GRANT EXECUTE ON FUNCTION api.approve_timesheet(integer), api.reject_timesheet(integer, text)
    TO payroll_manager, payroll_admin;
