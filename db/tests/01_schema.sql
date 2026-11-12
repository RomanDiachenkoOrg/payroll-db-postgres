-- Structure of the database: schemas, tables, enums, key functions.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(22);

SELECT has_schema('hr');
SELECT has_schema('payroll');
SELECT has_schema('audit');
SELECT has_schema('auth');
SELECT has_schema('api');

SELECT has_table('hr', 'department', 'hr.department exists');
SELECT has_table('hr', 'employee', 'hr.employee exists');
SELECT has_table('hr', 'salary_history', 'hr.salary_history exists');
SELECT has_table('payroll', 'timesheet', 'payroll.timesheet exists');
SELECT has_table('payroll', 'timesheet_entry', 'payroll.timesheet_entry exists');
SELECT has_table('payroll', 'pay_run', 'payroll.pay_run exists');
SELECT has_table('payroll', 'payslip', 'payroll.payslip exists');
SELECT has_table('audit', 'audit_log', 'audit.audit_log exists');

SELECT enum_has_labels('payroll', 'pay_run_status', ARRAY['draft', 'calculated', 'approved', 'paid']);
SELECT enum_has_labels('payroll', 'timesheet_status', ARRAY['draft', 'submitted', 'approved', 'rejected']);
SELECT enum_has_labels('hr', 'employment_type', ARRAY['salaried', 'hourly']);

SELECT col_is_unique('hr', 'employee', ARRAY['email'], 'employee email is unique');
SELECT fk_ok('hr', 'employee', 'department_id', 'hr', 'department', 'id');

SELECT has_function('payroll', 'calculate_pay_run', ARRAY['integer']);
SELECT has_function('api', 'login', ARRAY['text', 'text']);

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid = 'hr.employee'::regclass), 'RLS enabled on hr.employee');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid = 'payroll.payslip'::regclass), 'RLS enabled on payroll.payslip');

SELECT * FROM finish();
ROLLBACK;
