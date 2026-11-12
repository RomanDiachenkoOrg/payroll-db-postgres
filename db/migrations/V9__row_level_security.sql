-- Table privileges and row-level security.
--
-- API views are created WITH (security_invoker = true), so the policies below
-- are what actually limits what each role can see through PostgREST.
-- Workflow changes (approve, calculate, ...) go through SECURITY DEFINER
-- functions in the api schema which perform their own checks.

GRANT USAGE ON SCHEMA api TO web_anon, payroll_employee, payroll_manager, payroll_admin;
GRANT USAGE ON SCHEMA hr, payroll, auth TO payroll_employee, payroll_manager, payroll_admin;
GRANT USAGE ON SCHEMA audit TO payroll_admin;

GRANT SELECT ON ALL TABLES IN SCHEMA hr TO payroll_employee, payroll_manager;
GRANT SELECT ON ALL TABLES IN SCHEMA payroll TO payroll_employee, payroll_manager;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA hr TO payroll_admin;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA payroll TO payroll_admin;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA hr, payroll TO payroll_admin;

GRANT SELECT ON audit.audit_log TO payroll_admin;
GRANT SELECT (id, email, role, employee_id, is_active, last_login_at, created_at, updated_at)
    ON auth.app_user TO payroll_admin;
GRANT UPDATE (role, is_active) ON auth.app_user TO payroll_admin;

------------------------------------------------------------------------------
-- hr.employee
------------------------------------------------------------------------------
ALTER TABLE hr.employee ENABLE ROW LEVEL SECURITY;

CREATE POLICY employee_admin ON hr.employee
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY employee_manager_read ON hr.employee
    FOR SELECT TO payroll_manager
    USING (department_id = auth.department_id());

CREATE POLICY employee_self_read ON hr.employee
    FOR SELECT TO payroll_employee, payroll_manager
    USING (id = auth.employee_id());

------------------------------------------------------------------------------
-- hr.salary_history
------------------------------------------------------------------------------
ALTER TABLE hr.salary_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY salary_history_admin ON hr.salary_history
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY salary_history_visible_employee ON hr.salary_history
    FOR SELECT TO payroll_employee, payroll_manager
    USING (EXISTS (SELECT 1 FROM hr.employee e WHERE e.id = salary_history.employee_id));

------------------------------------------------------------------------------
-- payroll.employee_deduction
------------------------------------------------------------------------------
ALTER TABLE payroll.employee_deduction ENABLE ROW LEVEL SECURITY;

CREATE POLICY employee_deduction_admin ON payroll.employee_deduction
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY employee_deduction_self ON payroll.employee_deduction
    FOR SELECT TO payroll_employee, payroll_manager
    USING (employee_id = auth.employee_id());

------------------------------------------------------------------------------
-- payroll.timesheet / timesheet_entry
------------------------------------------------------------------------------
ALTER TABLE payroll.timesheet ENABLE ROW LEVEL SECURITY;

CREATE POLICY timesheet_admin ON payroll.timesheet
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY timesheet_visible_employee ON payroll.timesheet
    FOR SELECT TO payroll_employee, payroll_manager
    USING (EXISTS (SELECT 1 FROM hr.employee e WHERE e.id = timesheet.employee_id));

ALTER TABLE payroll.timesheet_entry ENABLE ROW LEVEL SECURITY;

CREATE POLICY timesheet_entry_admin ON payroll.timesheet_entry
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY timesheet_entry_visible ON payroll.timesheet_entry
    FOR SELECT TO payroll_employee, payroll_manager
    USING (EXISTS (SELECT 1 FROM payroll.timesheet t WHERE t.id = timesheet_entry.timesheet_id));

------------------------------------------------------------------------------
-- payroll.pay_run / payslip
------------------------------------------------------------------------------
ALTER TABLE payroll.pay_run ENABLE ROW LEVEL SECURITY;

CREATE POLICY pay_run_admin ON payroll.pay_run
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY pay_run_manager_read ON payroll.pay_run
    FOR SELECT TO payroll_manager USING (true);

CREATE POLICY pay_run_employee_read ON payroll.pay_run
    FOR SELECT TO payroll_employee
    USING (status IN ('approved', 'paid'));

ALTER TABLE payroll.payslip ENABLE ROW LEVEL SECURITY;

CREATE POLICY payslip_admin ON payroll.payslip
    TO payroll_admin USING (true) WITH CHECK (true);

CREATE POLICY payslip_manager_read ON payroll.payslip
    FOR SELECT TO payroll_manager
    USING (department_id = auth.department_id());

CREATE POLICY payslip_self_read ON payroll.payslip
    FOR SELECT TO payroll_employee, payroll_manager
    USING (employee_id = auth.employee_id()
           AND EXISTS (SELECT 1 FROM payroll.pay_run r
                        WHERE r.id = payslip.pay_run_id
                          AND r.status IN ('approved', 'paid')));
