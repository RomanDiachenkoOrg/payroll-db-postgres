-- Demo data loaded by the seed migrations.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(7);

SELECT is((SELECT count(*)::int FROM hr.department), 5, 'five departments');
SELECT cmp_ok((SELECT count(*)::int FROM hr.employee), '>=', 25, 'at least 25 employees');
SELECT cmp_ok((SELECT count(*)::int FROM hr.employee WHERE status = 'inactive'), '>', 0, 'some inactive employees');
SELECT is((SELECT count(*)::int FROM payroll.pay_run WHERE status = 'paid'), 2, 'two paid pay runs');
SELECT is((SELECT count(*)::int FROM payroll.pay_run WHERE status = 'draft'), 1, 'one draft pay run');
SELECT set_eq('SELECT email::text FROM auth.app_user WHERE is_active',
              ARRAY['admin@acme.test', 'manager@acme.test', 'employee@acme.test', 'zoe.harper@acme.test'],
              'active demo accounts');
SELECT cmp_ok((SELECT count(*)::int FROM audit.audit_log), '>', 0, 'audit log has entries');

SELECT * FROM finish();
ROLLBACK;
