-- Pay-run calculation and workflow.
--
-- Monthly rules:
--   salaried  gross = annual_salary / 12
--   hourly    gross = rate * regular + rate * 1.5 * overtime, overtime = hours over 40 per week
--   tax       progressive over payroll.tax_bracket
--   social    payroll.rate_setting 'SOCIAL'  (% of gross)
--   pension   payroll.rate_setting 'PENSION' (% of gross, only when opted in)
--   other     sum of payroll.employee_deduction
--   net       gross - tax - social - pension - other, rounded half-up to cents

CREATE FUNCTION payroll.round_money(amount numeric) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT round(amount, 2);
$$;

CREATE FUNCTION payroll.rate(p_code text) RETURNS numeric
LANGUAGE sql STABLE AS $$
    SELECT s.rate FROM payroll.rate_setting s WHERE s.code = p_code;
$$;

-- Progressive tax on a monthly gross amount (not rounded).
CREATE FUNCTION payroll.income_tax(p_gross numeric) RETURNS numeric
LANGUAGE sql STABLE AS $$
    SELECT coalesce(sum((least(p_gross, coalesce(b.upper_bound, p_gross)) - b.lower_bound) * b.rate), 0)
      FROM payroll.tax_bracket b
     WHERE p_gross > b.lower_bound;
$$;

-- Regular / overtime hours worked by an employee in weeks starting inside the period.
CREATE FUNCTION payroll.employee_hours(p_employee_id integer, p_from date, p_to date,
                                       OUT regular_hours numeric, OUT overtime_hours numeric)
LANGUAGE sql STABLE AS $$
    WITH weekly AS (
        SELECT t.id, sum(e.hours) AS total
          FROM payroll.timesheet t
          JOIN payroll.timesheet_entry e ON e.timesheet_id = t.id
         WHERE t.employee_id = p_employee_id
           AND t.week_start BETWEEN p_from AND p_to
           AND t.status NOT IN ('draft', 'rejected')
         GROUP BY t.id
    )
    SELECT coalesce(sum(least(total, 40)), 0),
           coalesce(sum(greatest(total - 40, 0)), 0)
      FROM weekly;
$$;

CREATE FUNCTION payroll.calculate_pay_run(p_pay_run_id integer) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE
    v_run          payroll.pay_run%ROWTYPE;
    v_social_rate  numeric := payroll.rate('SOCIAL');
    v_pension_rate numeric := payroll.rate('PENSION');
    emp            record;
    v_salary       numeric;
    v_rate         numeric;
    v_regular      numeric;
    v_overtime     numeric;
    v_gross        numeric;
    v_tax          numeric;
    v_social       numeric;
    v_pension      numeric;
    v_other        numeric;
    v_count        integer := 0;
BEGIN
    SELECT * INTO v_run FROM payroll.pay_run WHERE id = p_pay_run_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pay run % does not exist', p_pay_run_id USING ERRCODE = 'no_data_found';
    END IF;
    IF v_run.status NOT IN ('draft', 'calculated') THEN
        RAISE EXCEPTION 'Pay run % is % and cannot be recalculated', p_pay_run_id, v_run.status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    DELETE FROM payroll.payslip WHERE pay_run_id = p_pay_run_id;

    FOR emp IN
        SELECT e.*
          FROM hr.employee e
         WHERE e.hire_date <= v_run.period_end
           AND (e.termination_date IS NULL OR e.termination_date >= v_run.period_start)
         ORDER BY e.id
    LOOP
        SELECT p.annual_salary, p.hourly_rate INTO v_salary, v_rate
          FROM hr.pay_as_of(emp.id, v_run.period_end) p;

        IF emp.employment_type = 'salaried' THEN
            v_regular  := 0;
            v_overtime := 0;
            v_gross    := payroll.round_money(v_salary / 12);
        ELSE
            SELECT h.regular_hours, h.overtime_hours INTO v_regular, v_overtime
              FROM payroll.employee_hours(emp.id, v_run.period_start, v_run.period_end) h;
            -- hourly staff without approved time get no payslip
            CONTINUE WHEN v_regular + v_overtime = 0;
            v_gross := payroll.round_money(v_rate * v_regular + v_rate * 1.5 * v_overtime);
        END IF;

        v_tax     := payroll.income_tax(v_gross);
        v_social  := v_gross * v_social_rate;
        v_pension := CASE WHEN emp.pension_opt_in THEN v_gross * v_pension_rate ELSE 0 END;

        SELECT coalesce(sum(d.amount), 0) INTO v_other
          FROM payroll.employee_deduction d
         WHERE d.employee_id = emp.id;

        INSERT INTO payroll.payslip (pay_run_id, employee_id, department_id, employment_type,
                                     annual_salary, hourly_rate, regular_hours, overtime_hours,
                                     gross, income_tax, social_contribution, pension, other_deductions, net)
        VALUES (p_pay_run_id, emp.id, emp.department_id, emp.employment_type,
                CASE WHEN emp.employment_type = 'salaried' THEN v_salary END,
                CASE WHEN emp.employment_type = 'hourly' THEN v_rate END,
                v_regular, v_overtime,
                v_gross,
                payroll.round_money(v_tax),
                payroll.round_money(v_social),
                payroll.round_money(v_pension),
                v_other,
                payroll.round_money(v_gross - v_tax - v_social - v_pension - v_other));

        v_count := v_count + 1;
    END LOOP;

    UPDATE payroll.pay_run
       SET status = 'calculated',
           calculated_at = now()
     WHERE id = p_pay_run_id;

    RETURN v_count;
END;
$$;

CREATE FUNCTION payroll.approve_pay_run(p_pay_run_id integer) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_status payroll.pay_run_status;
BEGIN
    SELECT status INTO v_status FROM payroll.pay_run WHERE id = p_pay_run_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pay run % does not exist', p_pay_run_id USING ERRCODE = 'no_data_found';
    END IF;
    IF v_status <> 'calculated' THEN
        RAISE EXCEPTION 'Only a calculated pay run can be approved (current status: %)', v_status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM payroll.payslip WHERE pay_run_id = p_pay_run_id) THEN
        RAISE EXCEPTION 'Pay run % has no payslips', p_pay_run_id
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    UPDATE payroll.pay_run
       SET status = 'approved',
           approved_at = now(),
           approved_by = audit.current_actor()
     WHERE id = p_pay_run_id;
END;
$$;

CREATE FUNCTION payroll.mark_pay_run_paid(p_pay_run_id integer) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_status payroll.pay_run_status;
BEGIN
    SELECT status INTO v_status FROM payroll.pay_run WHERE id = p_pay_run_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pay run % does not exist', p_pay_run_id USING ERRCODE = 'no_data_found';
    END IF;
    IF v_status <> 'approved' THEN
        RAISE EXCEPTION 'Only an approved pay run can be marked as paid (current status: %)', v_status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    UPDATE payroll.pay_run SET status = 'paid', paid_at = now() WHERE id = p_pay_run_id;
END;
$$;

-- Recalculates every pay run that is still open (used by the nightly job / after rate changes).
CREATE PROCEDURE payroll.recalculate_open_pay_runs()
LANGUAGE plpgsql AS $$
DECLARE
    r record;
BEGIN
    FOR r IN SELECT id FROM payroll.pay_run WHERE status = 'calculated' ORDER BY period_start LOOP
        PERFORM payroll.calculate_pay_run(r.id);
    END LOOP;
END;
$$;

------------------------------------------------------------------------------
-- Workflow guards
------------------------------------------------------------------------------

CREATE FUNCTION payroll.pay_run_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.status NOT IN ('draft', 'calculated') THEN
            RAISE EXCEPTION 'A % pay run cannot be deleted', OLD.status
                USING ERRCODE = 'object_not_in_prerequisite_state';
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.status = 'paid' THEN
        RAISE EXCEPTION 'Pay run % is paid and locked', OLD.id
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    IF NEW.status IS DISTINCT FROM OLD.status
       AND (OLD.status, NEW.status) NOT IN (('draft', 'calculated'),
                                            ('calculated', 'draft'),
                                            ('calculated', 'approved'),
                                            ('approved', 'paid')) THEN
        RAISE EXCEPTION 'Invalid pay run status change: % -> %', OLD.status, NEW.status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    IF OLD.status IN ('approved') AND (NEW.period_start, NEW.period_end, NEW.pay_date)
                                  IS DISTINCT FROM (OLD.period_start, OLD.period_end, OLD.pay_date) THEN
        RAISE EXCEPTION 'The period of an approved pay run cannot be changed'
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    -- editing the period of a calculated run invalidates the calculation
    IF OLD.status = 'calculated' AND NEW.status = 'calculated'
       AND (NEW.period_start, NEW.period_end) IS DISTINCT FROM (OLD.period_start, OLD.period_end) THEN
        NEW.status := 'draft';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER pay_run_guard
    BEFORE UPDATE OR DELETE ON payroll.pay_run
    FOR EACH ROW EXECUTE FUNCTION payroll.pay_run_guard();

CREATE FUNCTION payroll.payslip_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_status payroll.pay_run_status;
BEGIN
    SELECT status INTO v_status
      FROM payroll.pay_run
     WHERE id = CASE WHEN TG_OP = 'DELETE' THEN OLD.pay_run_id ELSE NEW.pay_run_id END;

    IF v_status IN ('approved', 'paid') THEN
        RAISE EXCEPTION 'Payslips of an % pay run cannot be changed', v_status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$$;

CREATE TRIGGER payslip_guard
    BEFORE INSERT OR UPDATE OR DELETE ON payroll.payslip
    FOR EACH ROW EXECUTE FUNCTION payroll.payslip_guard();

CREATE FUNCTION payroll.timesheet_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.status NOT IN ('draft', 'rejected') THEN
            RAISE EXCEPTION 'Only draft or rejected timesheets can be deleted'
                USING ERRCODE = 'object_not_in_prerequisite_state';
        END IF;
        RETURN OLD;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF OLD.status = 'approved' AND NEW.status = 'approved' THEN
            RAISE EXCEPTION 'Approved timesheets are locked'
                USING ERRCODE = 'object_not_in_prerequisite_state';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status
           AND (OLD.status, NEW.status) NOT IN (('draft', 'submitted'),
                                                ('submitted', 'approved'),
                                                ('submitted', 'rejected'),
                                                ('submitted', 'draft'),
                                                ('rejected', 'draft'),
                                                ('rejected', 'submitted')) THEN
            RAISE EXCEPTION 'Invalid timesheet status change: % -> %', OLD.status, NEW.status
                USING ERRCODE = 'object_not_in_prerequisite_state';
        END IF;
        IF NEW.status <> 'rejected' THEN
            NEW.reject_reason := NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER timesheet_guard
    BEFORE UPDATE OR DELETE ON payroll.timesheet
    FOR EACH ROW EXECUTE FUNCTION payroll.timesheet_guard();

-- Hours can only be edited while the timesheet is a draft (or was sent back).
CREATE FUNCTION payroll.timesheet_entry_guard() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_status payroll.timesheet_status;
BEGIN
    SELECT status INTO v_status
      FROM payroll.timesheet
     WHERE id = CASE WHEN TG_OP = 'DELETE' THEN OLD.timesheet_id ELSE NEW.timesheet_id END;

    IF v_status IS NOT NULL AND v_status NOT IN ('draft', 'rejected') THEN
        RAISE EXCEPTION 'Hours of a % timesheet cannot be changed', v_status
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$$;

CREATE TRIGGER timesheet_entry_guard
    BEFORE INSERT OR UPDATE OR DELETE ON payroll.timesheet_entry
    FOR EACH ROW EXECUTE FUNCTION payroll.timesheet_entry_guard();
