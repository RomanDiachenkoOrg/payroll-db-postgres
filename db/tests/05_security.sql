-- Row-level security and API permissions per role.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(11);

-- employee (Sam Patel, Engineering)
SELECT set_config('request.jwt.claims',
       json_build_object('app_role', 'employee', 'email', 'employee@acme.test',
                         'employee_id', (SELECT id FROM hr.employee WHERE employee_no = 'E0005'),
                         'department_id', (SELECT id FROM hr.department WHERE code = 'ENG'))::text, true);
SET LOCAL ROLE payroll_employee;

SELECT is((SELECT count(*)::int FROM api.employees), 1, 'employee sees only own record');
SELECT ok((SELECT bool_and(employee_no = 'E0005') FROM api.payslips), 'employee sees only own payslips');
SELECT ok((SELECT count(*) FROM api.payslips) > 0, 'employee has payslips');
SELECT throws_ok($$ SELECT * FROM api.audit_log $$, '42501', NULL, 'employee cannot read the audit log');
SELECT throws_ok($$ SELECT api.calculate_pay_run(1) $$, '42501', NULL, 'employee cannot calculate pay runs');
SELECT throws_ok($$ UPDATE api.employees SET job_title = 'x' $$, '42501', NULL, 'employee cannot edit employees');

RESET ROLE;

-- manager (Daniel Reed, Engineering)
SELECT set_config('request.jwt.claims',
       json_build_object('app_role', 'manager', 'email', 'manager@acme.test',
                         'employee_id', (SELECT id FROM hr.employee WHERE employee_no = 'E0001'),
                         'department_id', (SELECT id FROM hr.department WHERE code = 'ENG'))::text, true);
SET LOCAL ROLE payroll_manager;

SELECT ok((SELECT bool_and(department = 'Engineering') FROM api.employee_directory), 'manager sees own department only');
SELECT ok((SELECT bool_and(department = 'Engineering') FROM api.timesheets), 'manager sees department timesheets');
SELECT throws_ok(
    $$ SELECT api.approve_timesheet((SELECT id FROM api.timesheets WHERE status = 'approved' LIMIT 1)) $$,
    '55000', NULL, 'an already approved timesheet cannot be approved again');

RESET ROLE;

-- admin
SELECT set_config('request.jwt.claims', '{"app_role":"admin","email":"admin@acme.test","user_id":1}', true);
SET LOCAL ROLE payroll_admin;
SELECT ok((SELECT count(*) FROM api.employee_directory) >= 25, 'admin sees all employees');
SELECT ok((SELECT count(*) FROM api.audit_log) > 0, 'admin reads the audit log');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
