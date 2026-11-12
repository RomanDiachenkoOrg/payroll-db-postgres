-- HR business rules enforced by triggers.

-- Normalises and validates an employee row before it is written.
CREATE FUNCTION hr.employee_before_write() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.first_name := btrim(NEW.first_name);
    NEW.last_name  := btrim(NEW.last_name);
    NEW.email      := lower(btrim(NEW.email));

    IF TG_OP = 'INSERT' THEN
        IF NEW.hire_date > current_date THEN
            RAISE EXCEPTION 'Hire date cannot be in the future'
                USING ERRCODE = 'check_violation', HINT = 'Use today''s date or earlier';
        END IF;
        NEW.status := coalesce(NEW.status, 'active');
    END IF;

    -- keep pay basis consistent with employment type
    IF NEW.employment_type = 'salaried' THEN
        NEW.hourly_rate := NULL;
    ELSE
        NEW.annual_salary := NULL;
    END IF;

    -- deactivation / reactivation bookkeeping
    IF NEW.status = 'inactive' AND NEW.termination_date IS NULL THEN
        NEW.termination_date := greatest(current_date, NEW.hire_date);
    ELSIF NEW.status = 'active' AND TG_OP = 'UPDATE' AND OLD.status = 'inactive' THEN
        NEW.termination_date := NULL;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER employee_before_write
    BEFORE INSERT OR UPDATE ON hr.employee
    FOR EACH ROW EXECUTE FUNCTION hr.employee_before_write();

-- Every employee starts with a salary history row; direct pay changes on the
-- employee record are mirrored into the history as well.
CREATE FUNCTION hr.employee_track_pay() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    -- changes coming from hr.salary_history itself are already recorded
    IF pg_trigger_depth() > 1 THEN
        RETURN NULL;
    END IF;

    IF TG_OP = 'INSERT' THEN
        INSERT INTO hr.salary_history (employee_id, effective_date, annual_salary, hourly_rate, reason)
        VALUES (NEW.id, NEW.hire_date, NEW.annual_salary, NEW.hourly_rate, 'Starting pay');
    ELSIF NEW.annual_salary IS DISTINCT FROM OLD.annual_salary
       OR NEW.hourly_rate IS DISTINCT FROM OLD.hourly_rate THEN
        INSERT INTO hr.salary_history (employee_id, effective_date, annual_salary, hourly_rate, reason)
        VALUES (NEW.id, current_date, NEW.annual_salary, NEW.hourly_rate, 'Pay updated on employee record')
        ON CONFLICT (employee_id, effective_date) DO UPDATE
            SET annual_salary = EXCLUDED.annual_salary,
                hourly_rate   = EXCLUDED.hourly_rate,
                reason        = EXCLUDED.reason;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER employee_track_pay
    AFTER INSERT OR UPDATE OF annual_salary, hourly_rate ON hr.employee
    FOR EACH ROW EXECUTE FUNCTION hr.employee_track_pay();

-- A salary history row that is already effective and is the most recent one
-- becomes the employee's current pay.
CREATE FUNCTION hr.salary_history_apply() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_type hr.employment_type;
BEGIN
    SELECT employment_type INTO v_type FROM hr.employee WHERE id = NEW.employee_id;

    IF v_type = 'salaried' AND NEW.annual_salary IS NULL
       OR v_type = 'hourly' AND NEW.hourly_rate IS NULL THEN
        RAISE EXCEPTION 'A % employee needs % in the salary history',
            v_type, CASE v_type WHEN 'salaried' THEN 'an annual salary' ELSE 'an hourly rate' END
            USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.effective_date <= current_date
       AND NOT EXISTS (SELECT 1
                         FROM hr.salary_history h
                        WHERE h.employee_id = NEW.employee_id
                          AND h.effective_date > NEW.effective_date
                          AND h.effective_date <= current_date) THEN
        UPDATE hr.employee
           SET annual_salary = NEW.annual_salary,
               hourly_rate   = NEW.hourly_rate
         WHERE id = NEW.employee_id
           AND (annual_salary IS DISTINCT FROM NEW.annual_salary
                OR hourly_rate IS DISTINCT FROM NEW.hourly_rate);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER salary_history_apply
    AFTER INSERT OR UPDATE ON hr.salary_history
    FOR EACH ROW EXECUTE FUNCTION hr.salary_history_apply();

-- Pay basis in force on a given date (falls back to the employee's current pay).
CREATE FUNCTION hr.pay_as_of(p_employee_id integer, p_date date,
                             OUT annual_salary numeric, OUT hourly_rate numeric)
LANGUAGE sql STABLE AS $$
    SELECT coalesce(h.annual_salary, e.annual_salary),
           coalesce(h.hourly_rate, e.hourly_rate)
      FROM hr.employee e
      LEFT JOIN LATERAL (SELECT sh.annual_salary, sh.hourly_rate
                           FROM hr.salary_history sh
                          WHERE sh.employee_id = e.id
                            AND sh.effective_date <= p_date
                          ORDER BY sh.effective_date DESC
                          LIMIT 1) h ON true
     WHERE e.id = p_employee_id;
$$;
