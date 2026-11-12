-- Pay run and timesheet status workflow, locking rules.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(10);

SELECT throws_ok(
    $$ UPDATE payroll.pay_run SET notes = 'changed' WHERE status = 'paid' $$,
    '55000', NULL, 'paid pay runs are locked');

SELECT throws_ok(
    $$ DELETE FROM payroll.payslip WHERE pay_run_id = (SELECT min(id) FROM payroll.pay_run WHERE status = 'paid') $$,
    '55000', NULL, 'payslips of a paid run cannot be deleted');

SELECT throws_ok(
    $$ SELECT payroll.approve_pay_run((SELECT id FROM payroll.pay_run WHERE status = 'draft')) $$,
    '55000', NULL, 'a draft run cannot be approved');

SELECT throws_ok(
    $$ SELECT payroll.mark_pay_run_paid((SELECT id FROM payroll.pay_run WHERE status = 'draft')) $$,
    '55000', NULL, 'a draft run cannot be paid');

SELECT throws_ok(
    $$ INSERT INTO payroll.pay_run (period_start, period_end, pay_date) VALUES ('2026-10-15', '2026-11-14', '2026-11-14') $$,
    '23P01', NULL, 'overlapping periods are rejected');

-- happy path on the November run
SELECT lives_ok($$ SELECT payroll.calculate_pay_run((SELECT id FROM payroll.pay_run WHERE period_start = '2026-11-01')) $$,
                'calculate November');
SELECT lives_ok($$ SELECT payroll.approve_pay_run((SELECT id FROM payroll.pay_run WHERE period_start = '2026-11-01')) $$,
                'approve November');
SELECT lives_ok($$ SELECT payroll.mark_pay_run_paid((SELECT id FROM payroll.pay_run WHERE period_start = '2026-11-01')) $$,
                'pay November');

SELECT throws_ok(
    $$ UPDATE payroll.timesheet_entry SET hours = 1
        WHERE timesheet_id = (SELECT min(id) FROM payroll.timesheet WHERE status = 'approved') $$,
    '55000', NULL, 'hours of an approved timesheet cannot change');

SELECT throws_ok(
    $$ UPDATE payroll.timesheet SET status = 'approved' WHERE status = 'draft' $$,
    '55000', NULL, 'draft timesheets cannot jump to approved');

SELECT * FROM finish();
ROLLBACK;
