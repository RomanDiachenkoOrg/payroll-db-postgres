-- API views exposed through PostgREST.
-- All views run with the caller's privileges so row-level security applies.

DROP VIEW IF EXISTS api.departments CASCADE;
DROP VIEW IF EXISTS api.employees CASCADE;
DROP VIEW IF EXISTS api.employee_directory CASCADE;
DROP VIEW IF EXISTS api.salary_history CASCADE;
DROP VIEW IF EXISTS api.employee_deductions CASCADE;
DROP VIEW IF EXISTS api.deduction_types CASCADE;
DROP VIEW IF EXISTS api.timesheets CASCADE;
DROP VIEW IF EXISTS api.pay_runs CASCADE;
DROP VIEW IF EXISTS api.payslips CASCADE;
DROP VIEW IF EXISTS api.tax_brackets CASCADE;
DROP VIEW IF EXISTS api.rate_settings CASCADE;
DROP VIEW IF EXISTS api.users CASCADE;
DROP VIEW IF EXISTS api.audit_log CASCADE;

-- Departments (updatable: code, name, cost_center)
CREATE VIEW api.departments WITH (security_invoker = true) AS
SELECT d.id,
       d.code,
       d.name,
       d.cost_center,
       (SELECT count(*) FROM hr.employee e
         WHERE e.department_id = d.id AND e.status = 'active') AS active_employees,
       d.created_at,
       d.updated_at
  FROM hr.department d;

-- Employees (simple, updatable view used for create / edit)
CREATE VIEW api.employees WITH (security_invoker = true) AS
SELECT e.id,
       e.employee_no,
       e.first_name,
       e.last_name,
       e.email,
       e.phone,
       e.department_id,
       e.job_title,
       e.employment_type,
       e.annual_salary,
       e.hourly_rate,
       e.hire_date,
       e.termination_date,
       e.status,
       e.pension_opt_in,
       e.created_at,
       e.updated_at
  FROM hr.employee e;

-- Employees with display columns (read-only list / search)
CREATE VIEW api.employee_directory WITH (security_invoker = true) AS
SELECT e.id,
       e.employee_no,
       e.first_name,
       e.last_name,
       e.first_name || ' ' || e.last_name AS full_name,
       e.email,
       e.department_id,
       d.name AS department,
       e.job_title,
       e.employment_type,
       e.annual_salary,
       e.hourly_rate,
       e.hire_date,
       e.termination_date,
       e.status,
       lower(e.first_name || ' ' || e.last_name || ' ' || e.email || ' ' || e.employee_no) AS search_text
  FROM hr.employee e
  JOIN hr.department d ON d.id = e.department_id;

CREATE VIEW api.salary_history WITH (security_invoker = true) AS
SELECT h.id,
       h.employee_id,
       h.effective_date,
       h.annual_salary,
       h.hourly_rate,
       h.reason,
       h.created_at,
       h.created_by
  FROM hr.salary_history h;

CREATE VIEW api.deduction_types WITH (security_invoker = true) AS
SELECT t.id, t.code, t.name, t.default_amount, t.is_active
  FROM payroll.deduction_type t;

CREATE VIEW api.employee_deductions WITH (security_invoker = true) AS
SELECT d.employee_id,
       d.deduction_type_id,
       t.code,
       t.name,
       d.amount
  FROM payroll.employee_deduction d
  JOIN payroll.deduction_type t ON t.id = d.deduction_type_id;

CREATE VIEW api.timesheets WITH (security_invoker = true) AS
SELECT t.id,
       t.employee_id,
       e.first_name || ' ' || e.last_name AS employee_name,
       e.department_id,
       d.name AS department,
       t.week_start,
       t.week_start + 6 AS week_end,
       t.status,
       t.notes,
       coalesce(h.hours, ARRAY[0, 0, 0, 0, 0, 0, 0]::numeric[]) AS hours,
       coalesce(h.total, 0) AS total_hours,
       t.submitted_at,
       t.decided_at,
       t.decided_by,
       t.reject_reason,
       t.updated_at
  FROM payroll.timesheet t
  JOIN hr.employee e ON e.id = t.employee_id
  JOIN hr.department d ON d.id = e.department_id
  LEFT JOIN LATERAL (
      SELECT array_agg(coalesce(te.hours, 0) ORDER BY g.day_index) AS hours,
             sum(te.hours) AS total
        FROM generate_series(0, 6) AS g(day_index)
        LEFT JOIN payroll.timesheet_entry te
               ON te.timesheet_id = t.id AND te.day_index = g.day_index
  ) h ON true;

CREATE VIEW api.pay_runs WITH (security_invoker = true) AS
SELECT r.id,
       r.period_start,
       r.period_end,
       r.pay_date,
       r.status,
       r.notes,
       r.created_by,
       r.created_at,
       r.calculated_at,
       r.approved_at,
       r.approved_by,
       r.paid_at,
       coalesce(s.payslip_count, 0) AS payslip_count,
       coalesce(s.total_gross, 0)   AS total_gross,
       coalesce(s.total_net, 0)     AS total_net
  FROM payroll.pay_run r
  LEFT JOIN LATERAL (
      SELECT count(*) AS payslip_count, sum(p.gross) AS total_gross, sum(p.net) AS total_net
        FROM payroll.payslip p
       WHERE p.pay_run_id = r.id
  ) s ON true;

CREATE VIEW api.payslips WITH (security_invoker = true) AS
SELECT p.id,
       p.pay_run_id,
       r.period_start,
       r.period_end,
       r.pay_date,
       r.status AS pay_run_status,
       p.employee_id,
       e.employee_no,
       e.first_name || ' ' || e.last_name AS employee_name,
       e.job_title,
       p.department_id,
       d.name AS department,
       p.employment_type,
       p.annual_salary,
       p.hourly_rate,
       p.regular_hours,
       p.overtime_hours,
       p.gross,
       p.income_tax,
       p.social_contribution,
       p.pension,
       p.other_deductions,
       p.net
  FROM payroll.payslip p
  JOIN payroll.pay_run r ON r.id = p.pay_run_id
  JOIN hr.employee e ON e.id = p.employee_id
  JOIN hr.department d ON d.id = p.department_id;

-- Tax configuration (updatable by admins)
CREATE VIEW api.tax_brackets WITH (security_invoker = true) AS
SELECT b.id, b.lower_bound, b.upper_bound, b.rate, b.updated_at
  FROM payroll.tax_bracket b;

CREATE VIEW api.rate_settings WITH (security_invoker = true) AS
SELECT s.code, s.description, s.rate, s.updated_at
  FROM payroll.rate_setting s;

CREATE VIEW api.users WITH (security_invoker = true) AS
SELECT u.id,
       u.email,
       u.role,
       u.employee_id,
       e.first_name || ' ' || e.last_name AS employee_name,
       u.is_active,
       u.last_login_at,
       u.created_at
  FROM auth.app_user u
  LEFT JOIN hr.employee e ON e.id = u.employee_id;

CREATE VIEW api.audit_log WITH (security_invoker = true) AS
SELECT a.id,
       a.occurred_at,
       a.actor,
       a.db_role,
       a.action,
       a.table_name,
       a.record_id,
       a.changed_fields,
       a.old_data,
       a.new_data
  FROM audit.audit_log a;

-- Privileges -----------------------------------------------------------------

GRANT SELECT ON api.departments, api.employees, api.employee_directory, api.salary_history,
                api.deduction_types, api.employee_deductions, api.timesheets, api.pay_runs,
                api.payslips, api.tax_brackets, api.rate_settings
   TO payroll_employee, payroll_manager, payroll_admin;

GRANT INSERT, UPDATE ON api.departments TO payroll_admin;
GRANT INSERT, UPDATE ON api.employees TO payroll_admin;
GRANT UPDATE ON api.tax_brackets, api.rate_settings TO payroll_admin;
GRANT SELECT ON api.users, api.audit_log TO payroll_admin;
