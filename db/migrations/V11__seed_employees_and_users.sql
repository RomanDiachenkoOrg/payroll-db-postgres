-- Demo employees, salary changes, deductions and login accounts.
-- Demo password for every account: Passw0rd!

SELECT set_config('request.jwt.claims', '{"email":"admin@acme.test"}', true);

INSERT INTO hr.employee (employee_no, first_name, last_name, email, phone, department_id, job_title,
                         employment_type, annual_salary, hourly_rate, hire_date, pension_opt_in)
SELECT v.employee_no, v.first_name, v.last_name, v.email, v.phone, d.id, v.job_title,
       v.employment_type::hr.employment_type, v.annual_salary, v.hourly_rate, v.hire_date::date, v.pension
  FROM (VALUES
    ('E0001', 'Daniel',  'Reed',      'daniel.reed@acme.test',      '+1 555 0101', 'ENG', 'Engineering Manager',       'salaried', 125000.00, NULL::numeric, '2018-03-12', true),
    ('E0002', 'Priya',   'Natarajan', 'priya.natarajan@acme.test',  '+1 555 0102', 'ENG', 'Senior Software Engineer',  'salaried', 108000.00, NULL, '2019-07-01', true),
    ('E0003', 'Marcus',  'Bell',      'marcus.bell@acme.test',      '+1 555 0103', 'ENG', 'Software Engineer',         'salaried',  90000.00, NULL, '2021-02-15', false),
    ('E0004', 'Sofia',   'Alvarez',   'sofia.alvarez@acme.test',    '+1 555 0104', 'ENG', 'Software Engineer',         'salaried',  93500.00, NULL, '2022-09-05', true),
    ('E0005', 'Sam',     'Patel',     'sam.patel@acme.test',        '+1 555 0105', 'ENG', 'Support Technician',        'hourly',   NULL, 26.00,  '2023-04-17', false),
    ('E0006', 'Hannah',  'Cole',      'hannah.cole@acme.test',      '+1 555 0106', 'ENG', 'DevOps Engineer',           'salaried', 104000.00, NULL, '2020-11-02', true),
    ('E0007', 'Ethan',   'Wright',    'ethan.wright@acme.test',     NULL,          'ENG', 'Junior Developer',          'hourly',   NULL, 24.75,  '2024-06-03', false),
    ('E0008', 'Laura',   'Chen',      'laura.chen@acme.test',       '+1 555 0108', 'FIN', 'Finance Director',          'salaried', 125000.00, NULL, '2017-01-09', true),
    ('E0009', 'Tom',     'Fischer',   'tom.fischer@acme.test',      '+1 555 0109', 'FIN', 'Accountant',                'salaried',  68000.00, NULL, '2020-05-18', true),
    ('E0010', 'Grace',   'Okafor',    'grace.okafor@acme.test',     '+1 555 0110', 'FIN', 'Payroll Specialist',        'salaried',  61000.00, NULL, '2021-08-23', false),
    ('E0011', 'Kevin',   'Doyle',     'kevin.doyle@acme.test',      NULL,          'FIN', 'Accounts Clerk',            'hourly',   NULL, 22.40,  '2022-01-10', false),
    ('E0012', 'Rachel',  'Kim',       'rachel.kim@acme.test',       '+1 555 0112', 'SAL', 'Sales Manager',             'salaried',  92000.00, NULL, '2018-10-01', true),
    ('E0013', 'Jorge',   'Ramos',     'jorge.ramos@acme.test',      '+1 555 0113', 'SAL', 'Account Executive',         'salaried',  72000.00, NULL, '2021-03-29', false),
    ('E0014', 'Emily',   'Stone',     'emily.stone@acme.test',      '+1 555 0114', 'SAL', 'Account Executive',         'salaried',  70500.00, NULL, '2022-07-11', true),
    ('E0015', 'Noah',    'Brooks',    'noah.brooks@acme.test',      NULL,          'SAL', 'Sales Associate',           'hourly',   NULL, 19.80,  '2024-02-19', false),
    ('E0016', 'Mia',     'Turner',    'mia.turner@acme.test',       NULL,          'SAL', 'Sales Associate',           'hourly',   NULL, 19.80,  '2023-09-04', true),
    ('E0017', 'Oliver',  'Grant',     'oliver.grant@acme.test',     '+1 555 0117', 'OPS', 'Operations Manager',        'salaried',  89000.00, NULL, '2019-04-08', true),
    ('E0018', 'Ava',     'Morales',   'ava.morales@acme.test',      '+1 555 0118', 'OPS', 'Logistics Coordinator',     'salaried',  54000.00, NULL, '2022-11-14', false),
    ('E0019', 'Liam',    'Novak',     'liam.novak@acme.test',       NULL,          'OPS', 'Warehouse Operative',       'hourly',   NULL, 17.50,  '2023-01-23', false),
    ('E0020', 'Chloe',   'Dubois',    'chloe.dubois@acme.test',     NULL,          'OPS', 'Warehouse Operative',       'hourly',   NULL, 18.25,  '2024-08-12', true),
    ('E0021', 'Isaac',   'Mensah',    'isaac.mensah@acme.test',     '+1 555 0121', 'OPS', 'Forklift Operator',         'hourly',   NULL, 21.10,  '2021-06-07', false),
    ('E0022', 'Zoe',     'Harper',    'zoe.harper@acme.test',       '+1 555 0122', 'HR',  'HR Manager',                'salaried',  86000.00, NULL, '2019-02-25', true),
    ('E0023', 'Ben',     'Carter',    'ben.carter@acme.test',       NULL,          'HR',  'Recruiter',                 'salaried',  58000.00, NULL, '2023-05-15', false),
    ('E0024', 'Nina',    'Rossi',     'nina.rossi@acme.test',       NULL,          'HR',  'HR Assistant',              'hourly',   NULL, 20.50,  '2025-01-06', true),
    ('E0025', 'Paul',    'Ivanov',    'paul.ivanov@acme.test',      '+1 555 0125', 'ENG', 'Software Engineer',         'salaried',  91000.00, NULL, '2020-03-02', false)
  ) AS v(employee_no, first_name, last_name, email, phone, dept_code, job_title, employment_type,
         annual_salary, hourly_rate, hire_date, pension)
  JOIN hr.department d ON d.code = v.dept_code
 ORDER BY v.employee_no;

SELECT setval('hr.employee_no_seq', 25);

-- Raises and rate changes
INSERT INTO hr.salary_history (employee_id, effective_date, annual_salary, hourly_rate, reason)
SELECT e.id, v.effective_date::date, v.annual_salary, v.hourly_rate, v.reason
  FROM (VALUES
    ('E0002', '2024-01-01', 118000.00, NULL::numeric, 'Promotion to Senior Software Engineer'),
    ('E0003', '2025-04-01',  96000.00, NULL, 'Annual review'),
    ('E0005', '2025-07-01',  NULL, 28.50, 'Annual review'),
    ('E0012', '2025-01-01',  98000.00, NULL, 'Annual review'),
    ('E0019', '2026-01-01',  NULL, 18.25, 'Rate alignment'),
    ('E0001', '2026-10-01', 132000.00, NULL, 'Annual review')
  ) AS v(employee_no, effective_date, annual_salary, hourly_rate, reason)
  JOIN hr.employee e ON e.employee_no = v.employee_no;

-- Leavers
UPDATE hr.employee SET status = 'inactive', termination_date = '2025-12-31' WHERE employee_no = 'E0011';
UPDATE hr.employee SET status = 'inactive', termination_date = '2026-06-30' WHERE employee_no = 'E0016';
UPDATE hr.employee SET status = 'inactive', termination_date = '2025-09-30' WHERE employee_no = 'E0025';

-- Fixed monthly deductions
INSERT INTO payroll.employee_deduction (employee_id, deduction_type_id, amount)
SELECT e.id, t.id, coalesce(v.amount, t.default_amount)
  FROM (VALUES
    ('E0001', 'HEALTH', NULL::numeric), ('E0001', 'DENTAL', NULL),
    ('E0002', 'HEALTH', NULL), ('E0003', 'HEALTH', NULL), ('E0004', 'HEALTH', NULL),
    ('E0004', 'GYM', NULL), ('E0005', 'UNION', NULL), ('E0006', 'HEALTH', NULL),
    ('E0006', 'DENTAL', NULL), ('E0008', 'HEALTH', 120.00), ('E0009', 'HEALTH', NULL),
    ('E0010', 'DENTAL', NULL), ('E0012', 'HEALTH', NULL), ('E0013', 'HEALTH', NULL),
    ('E0014', 'GYM', NULL), ('E0017', 'HEALTH', NULL), ('E0019', 'UNION', NULL),
    ('E0020', 'UNION', NULL), ('E0021', 'UNION', NULL), ('E0021', 'HEALTH', NULL),
    ('E0022', 'HEALTH', NULL), ('E0023', 'DENTAL', NULL)
  ) AS v(employee_no, type_code, amount)
  JOIN hr.employee e ON e.employee_no = v.employee_no
  JOIN payroll.deduction_type t ON t.code = v.type_code;

-- Login accounts
INSERT INTO auth.app_user (email, password_hash, role, employee_id)
VALUES
    ('admin@acme.test',    crypt('Passw0rd!', gen_salt('bf', 8)), 'admin',    NULL),
    ('manager@acme.test',  crypt('Passw0rd!', gen_salt('bf', 8)), 'manager',
        (SELECT id FROM hr.employee WHERE employee_no = 'E0001')),
    ('employee@acme.test', crypt('Passw0rd!', gen_salt('bf', 8)), 'employee',
        (SELECT id FROM hr.employee WHERE employee_no = 'E0005')),
    ('zoe.harper@acme.test', crypt('Passw0rd!', gen_salt('bf', 8)), 'admin',
        (SELECT id FROM hr.employee WHERE employee_no = 'E0022')),
    ('rachel.kim@acme.test', crypt('Passw0rd!', gen_salt('bf', 8)), 'manager',
        (SELECT id FROM hr.employee WHERE employee_no = 'E0012'));

UPDATE auth.app_user SET is_active = false WHERE email = 'rachel.kim@acme.test';
