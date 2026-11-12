-- Dashboard and reporting endpoints. These run with the caller's privileges,
-- so managers only see their department and employees only their own data.

CREATE OR REPLACE FUNCTION api.dashboard() RETURNS json
LANGUAGE sql STABLE
AS $$
    WITH paid_runs AS (
        SELECT r.id, r.period_start, r.period_end, r.pay_date,
               count(p.id) AS payslips,
               coalesce(sum(p.gross), 0) AS gross,
               coalesce(sum(p.net), 0)   AS net
          FROM payroll.pay_run r
          LEFT JOIN payroll.payslip p ON p.pay_run_id = r.id
         WHERE r.status = 'paid'
         GROUP BY r.id
    )
    SELECT json_build_object(
        'headcount',
            (SELECT count(*) FROM hr.employee e WHERE e.status = 'active'),
        'headcount_by_department',
            (SELECT coalesce(json_agg(x ORDER BY x.department), '[]'::json)
               FROM (SELECT d.name AS department, count(*) AS headcount
                       FROM hr.employee e JOIN hr.department d ON d.id = e.department_id
                      WHERE e.status = 'active'
                      GROUP BY d.name) x),
        'last_payroll',
            (SELECT row_to_json(l) FROM (SELECT * FROM paid_runs ORDER BY period_end DESC LIMIT 1) l),
        'pending_timesheets',
            (SELECT count(*) FROM payroll.timesheet t WHERE t.status = 'submitted'),
        'next_pay_date',
            coalesce((SELECT min(r.pay_date) FROM payroll.pay_run r
                       WHERE r.status <> 'paid' AND r.pay_date >= current_date),
                     (date_trunc('month', current_date) + interval '1 month - 1 day')::date),
        'open_pay_runs',
            (SELECT count(*) FROM payroll.pay_run r WHERE r.status <> 'paid'),
        'payroll_history',
            (SELECT coalesce(json_agg(h ORDER BY h.period_end), '[]'::json)
               FROM (SELECT * FROM paid_runs ORDER BY period_end DESC LIMIT 6) h)
    );
$$;

CREATE OR REPLACE FUNCTION api.payroll_cost_by_department(date_from date, date_to date)
RETURNS TABLE (department_id integer, department text, employees bigint, payslips bigint,
               gross numeric, income_tax numeric, social_contribution numeric, pension numeric,
               other_deductions numeric, net numeric)
LANGUAGE sql STABLE
AS $$
    SELECT d.id,
           d.name::text,
           count(DISTINCT p.employee_id),
           count(*),
           sum(p.gross),
           sum(p.income_tax),
           sum(p.social_contribution),
           sum(p.pension),
           sum(p.other_deductions),
           sum(p.net)
      FROM payroll.payslip p
      JOIN payroll.pay_run r ON r.id = p.pay_run_id
      JOIN hr.department d ON d.id = p.department_id
     WHERE r.status IN ('approved', 'paid')
       AND r.period_start >= date_from
       AND r.period_end <= date_to
     GROUP BY d.id, d.name
     ORDER BY d.name;
$$;

-- Payslip history of a single employee (used on the employee profile).
CREATE OR REPLACE FUNCTION api.employee_ytd(employee_id integer, for_year integer DEFAULT NULL)
RETURNS json
LANGUAGE sql STABLE
AS $$
    SELECT json_build_object(
        'year', coalesce(employee_ytd.for_year, extract(year FROM current_date)::int),
        'payslips', count(*),
        'gross', coalesce(sum(p.gross), 0),
        'income_tax', coalesce(sum(p.income_tax), 0),
        'net', coalesce(sum(p.net), 0)
    )
      FROM payroll.payslip p
      JOIN payroll.pay_run r ON r.id = p.pay_run_id
     WHERE p.employee_id = employee_ytd.employee_id
       AND r.status = 'paid'
       AND extract(year FROM r.pay_date) = coalesce(employee_ytd.for_year, extract(year FROM current_date)::int);
$$;

REVOKE EXECUTE ON FUNCTION api.dashboard(), api.payroll_cost_by_department(date, date),
                           api.employee_ytd(integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.dashboard(), api.employee_ytd(integer, integer)
    TO payroll_employee, payroll_manager, payroll_admin;
GRANT EXECUTE ON FUNCTION api.payroll_cost_by_department(date, date) TO payroll_manager, payroll_admin;
