-- Pay-run calculation rules.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap;
SELECT plan(16);

-- tax brackets: 0-1000 0%, 1000-4000 15%, >4000 25%
SELECT is(payroll.round_money(payroll.income_tax(800)), 0.00, 'no tax below 1000');
SELECT is(payroll.round_money(payroll.income_tax(1000)), 0.00, 'no tax at exactly 1000');
SELECT is(payroll.round_money(payroll.income_tax(2000)), 150.00, '15% band');
SELECT is(payroll.round_money(payroll.income_tax(4000)), 450.00, 'top of 15% band');
SELECT is(payroll.round_money(payroll.income_tax(5000)), 700.00, '25% above 4000');
SELECT is(payroll.round_money(2.345), 2.35, 'half-up rounding');

-- fixture: one salaried and one hourly employee, paid in a fresh period
INSERT INTO hr.employee (employee_no, first_name, last_name, email, department_id, employment_type,
                         annual_salary, hourly_rate, hire_date, pension_opt_in)
VALUES ('T0001', 'Test', 'Salaried', 't.salaried@example.test', (SELECT id FROM hr.department WHERE code = 'FIN'),
        'salaried', 60000, NULL, '2026-01-05', true),
       ('T0002', 'Test', 'Hourly', 't.hourly@example.test', (SELECT id FROM hr.department WHERE code = 'OPS'),
        'hourly', NULL, 20, '2026-01-05', false);

INSERT INTO payroll.employee_deduction (employee_id, deduction_type_id, amount)
SELECT e.id, t.id, 85 FROM hr.employee e, payroll.deduction_type t
 WHERE e.employee_no = 'T0001' AND t.code = 'HEALTH';

-- a 45h approved week (5h overtime) and a draft week that must be ignored
INSERT INTO payroll.timesheet (employee_id, week_start)
SELECT id, v.w FROM hr.employee, (VALUES (date '2027-01-04'), (date '2027-01-11')) AS v(w)
 WHERE employee_no = 'T0002';
INSERT INTO payroll.timesheet_entry (timesheet_id, day_index, hours)
SELECT t.id, d, 9
  FROM payroll.timesheet t JOIN hr.employee e ON e.id = t.employee_id
 CROSS JOIN generate_series(0, 4) AS d
 WHERE e.employee_no = 'T0002';
UPDATE payroll.timesheet t SET status = 'submitted' FROM hr.employee e
 WHERE e.id = t.employee_id AND e.employee_no = 'T0002' AND t.week_start = '2027-01-04';
UPDATE payroll.timesheet t SET status = 'approved' FROM hr.employee e
 WHERE e.id = t.employee_id AND e.employee_no = 'T0002' AND t.week_start = '2027-01-04';

SELECT is((SELECT regular_hours FROM payroll.employee_hours(
              (SELECT id FROM hr.employee WHERE employee_no = 'T0002'), '2027-01-01', '2027-01-31')),
          40::numeric, 'regular hours capped at 40 per week');
SELECT is((SELECT overtime_hours FROM payroll.employee_hours(
              (SELECT id FROM hr.employee WHERE employee_no = 'T0002'), '2027-01-01', '2027-01-31')),
          5::numeric, 'overtime above 40 hours, draft week ignored');

INSERT INTO payroll.pay_run (period_start, period_end, pay_date) VALUES ('2027-01-01', '2027-01-31', '2027-01-29');
SELECT ok(payroll.calculate_pay_run((SELECT id FROM payroll.pay_run WHERE period_start = '2027-01-01')) > 0,
          'calculation creates payslips');

SELECT results_eq(
    $$ SELECT gross, income_tax, social_contribution, pension, other_deductions, net
         FROM payroll.payslip p JOIN hr.employee e ON e.id = p.employee_id
        WHERE e.employee_no = 'T0001' $$,
    $$ VALUES (5000.00::numeric(12,2), 700.00::numeric(12,2), 250.00::numeric(12,2),
               150.00::numeric(12,2), 85.00::numeric(12,2), 3815.00::numeric(12,2)) $$,
    'salaried payslip breakdown');

SELECT results_eq(
    $$ SELECT regular_hours, overtime_hours, gross, income_tax, social_contribution, net
         FROM payroll.payslip p JOIN hr.employee e ON e.id = p.employee_id
        WHERE e.employee_no = 'T0002' $$,
    $$ VALUES (40.00::numeric(6,2), 5.00::numeric(6,2), 950.00::numeric(12,2), 0.00::numeric(12,2),
               47.50::numeric(12,2), 902.50::numeric(12,2)) $$,
    'hourly payslip with overtime at 1.5x');

SELECT is((SELECT status::text FROM payroll.pay_run WHERE period_start = '2027-01-01'), 'calculated',
          'run is calculated');

SELECT ok(NOT EXISTS (SELECT 1 FROM payroll.payslip p JOIN hr.employee e ON e.id = p.employee_id
                       JOIN payroll.pay_run r ON r.id = p.pay_run_id
                      WHERE r.period_start = '2027-01-01' AND e.termination_date < r.period_start),
          'leavers are not paid');

-- salary history is honoured
SELECT is((SELECT annual_salary FROM hr.pay_as_of((SELECT id FROM hr.employee WHERE employee_no = 'E0001'), '2026-09-30')),
          125000.00::numeric, 'pay as of September uses the old salary');
SELECT is((SELECT annual_salary FROM hr.pay_as_of((SELECT id FROM hr.employee WHERE employee_no = 'E0001'), '2026-10-31')),
          132000.00::numeric, 'pay as of October uses the raise');

SELECT is((SELECT gross FROM payroll.payslip p JOIN hr.employee e ON e.id = p.employee_id
            WHERE e.employee_no = 'E0001'
              AND p.pay_run_id = (SELECT id FROM payroll.pay_run WHERE period_start = '2026-10-01')),
          11000.00::numeric(12,2), 'October payslip reflects the raise');

SELECT * FROM finish();
ROLLBACK;
