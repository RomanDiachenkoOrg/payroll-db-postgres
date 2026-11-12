-- Login, validation rules and audit trail.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(10);

SELECT ok(array_length(string_to_array(api.login('admin@acme.test', 'Passw0rd!') ->> 'token', '.'), 1) = 3,
          'login returns a JWT');
SELECT is(api.login('ADMIN@acme.test', 'Passw0rd!') -> 'user' ->> 'role', 'admin', 'email is case-insensitive');
SELECT throws_ok($$ SELECT api.login('admin@acme.test', 'wrong') $$, '28P01', 'Invalid email or password',
                 'wrong password is rejected');
SELECT throws_ok($$ SELECT api.login('rachel.kim@acme.test', 'Passw0rd!') $$, '28P01', NULL,
                 'inactive account cannot log in');

SELECT throws_ok(
    $$ INSERT INTO hr.employee (first_name, last_name, email, department_id, employment_type, annual_salary, hire_date)
       VALUES ('Future', 'Hire', 'future.hire@acme.test', 1, 'salaried', 50000, current_date + 30) $$,
    '23514', 'Hire date cannot be in the future', 'future hire date rejected');

SELECT throws_ok(
    $$ INSERT INTO hr.employee (first_name, last_name, email, department_id, employment_type, annual_salary, hire_date)
       VALUES ('Dup', 'Email', 'DANIEL.REED@acme.test', 1, 'salaried', 50000, '2024-01-01') $$,
    '23505', NULL, 'duplicate email rejected (case-insensitive)');

SELECT throws_ok(
    $$ INSERT INTO hr.employee (first_name, last_name, email, department_id, employment_type, annual_salary, hire_date)
       VALUES ('Zero', 'Pay', 'zero.pay@acme.test', 1, 'salaried', 0, '2024-01-01') $$,
    '23514', NULL, 'salary must be positive');

SELECT set_config('request.jwt.claims', '{"app_role":"admin","email":"admin@acme.test"}', true);
SELECT throws_ok($$ SELECT api.delete_department((SELECT id FROM hr.department WHERE code = 'ENG')) $$,
                 '23503', NULL, 'department with active employees cannot be deleted');

UPDATE hr.employee SET job_title = 'Principal Engineer' WHERE employee_no = 'E0002';
SELECT is((SELECT changed_fields FROM audit.audit_log WHERE table_name = 'hr.employee' ORDER BY id DESC LIMIT 1),
          ARRAY['job_title'], 'audit log records changed fields');
SELECT is((SELECT actor FROM audit.audit_log ORDER BY id DESC LIMIT 1), 'admin@acme.test', 'audit actor from JWT');

SELECT * FROM finish();
ROLLBACK;
