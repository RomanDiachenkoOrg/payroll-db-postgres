-- HR endpoints (employees, departments, salary changes, users).

CREATE OR REPLACE FUNCTION api.deactivate_employee(employee_id integer, termination_date date DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');

    UPDATE hr.employee e
       SET status = 'inactive',
           termination_date = coalesce(deactivate_employee.termination_date, current_date)
     WHERE e.id = deactivate_employee.employee_id
       AND e.status = 'active';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Employee % is not active or does not exist', deactivate_employee.employee_id
            USING ERRCODE = 'no_data_found';
    END IF;

    -- leavers lose access to the system
    UPDATE auth.app_user u SET is_active = false WHERE u.employee_id = deactivate_employee.employee_id;
END;
$$;

CREATE OR REPLACE FUNCTION api.reactivate_employee(employee_id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');

    UPDATE hr.employee e
       SET status = 'active'
     WHERE e.id = reactivate_employee.employee_id
       AND e.status = 'inactive';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Employee % is not inactive or does not exist', reactivate_employee.employee_id
            USING ERRCODE = 'no_data_found';
    END IF;
END;
$$;

-- Records a raise / rate change. Changes effective today or earlier update the
-- employee's current pay (see hr.salary_history_apply).
CREATE OR REPLACE FUNCTION api.add_salary_change(employee_id integer, effective_date date,
                                                 amount numeric, reason text DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_type hr.employment_type;
    v_id   integer;
BEGIN
    PERFORM auth.require_role('admin');

    SELECT e.employment_type INTO v_type FROM hr.employee e WHERE e.id = add_salary_change.employee_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Employee % does not exist', add_salary_change.employee_id USING ERRCODE = 'no_data_found';
    END IF;
    IF add_salary_change.amount IS NULL OR add_salary_change.amount <= 0 THEN
        RAISE EXCEPTION 'Amount must be greater than zero' USING ERRCODE = 'check_violation';
    END IF;
    IF add_salary_change.effective_date IS NULL THEN
        RAISE EXCEPTION 'Effective date is required' USING ERRCODE = 'not_null_violation';
    END IF;

    INSERT INTO hr.salary_history (employee_id, effective_date, annual_salary, hourly_rate, reason, created_by)
    VALUES (add_salary_change.employee_id,
            add_salary_change.effective_date,
            CASE WHEN v_type = 'salaried' THEN add_salary_change.amount END,
            CASE WHEN v_type = 'hourly' THEN add_salary_change.amount END,
            nullif(btrim(add_salary_change.reason), ''),
            audit.current_actor())
    RETURNING id INTO v_id;

    RETURN v_id;
EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'A salary change already exists for %', add_salary_change.effective_date
            USING ERRCODE = 'unique_violation';
END;
$$;

CREATE OR REPLACE FUNCTION api.delete_department(id integer) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_active  integer;
    v_any     integer;
BEGIN
    PERFORM auth.require_role('admin');

    SELECT count(*) FILTER (WHERE e.status = 'active'), count(*)
      INTO v_active, v_any
      FROM hr.employee e
     WHERE e.department_id = delete_department.id;

    IF v_active > 0 THEN
        RAISE EXCEPTION 'Department has % active employee(s) and cannot be deleted', v_active
            USING ERRCODE = 'foreign_key_violation',
                  HINT = 'Move or deactivate the employees first';
    END IF;
    IF v_any > 0 THEN
        RAISE EXCEPTION 'Department still has former employees on record and cannot be deleted'
            USING ERRCODE = 'foreign_key_violation';
    END IF;

    DELETE FROM hr.department d WHERE d.id = delete_department.id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Department % does not exist', delete_department.id USING ERRCODE = 'no_data_found';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION api.update_user(id integer, role auth.app_role, is_active boolean) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    PERFORM auth.require_role('admin');

    IF update_user.id = (auth.claims() ->> 'user_id')::integer AND NOT update_user.is_active THEN
        RAISE EXCEPTION 'You cannot deactivate your own account' USING ERRCODE = 'check_violation';
    END IF;

    UPDATE auth.app_user u
       SET role = update_user.role,
           is_active = update_user.is_active
     WHERE u.id = update_user.id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'User % does not exist', update_user.id USING ERRCODE = 'no_data_found';
    END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION api.deactivate_employee(integer, date), api.reactivate_employee(integer),
                           api.add_salary_change(integer, date, numeric, text), api.delete_department(integer),
                           api.update_user(integer, auth.app_role, boolean)
    FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.deactivate_employee(integer, date), api.reactivate_employee(integer),
                          api.add_salary_change(integer, date, numeric, text), api.delete_department(integer),
                          api.update_user(integer, auth.app_role, boolean)
    TO payroll_admin;
