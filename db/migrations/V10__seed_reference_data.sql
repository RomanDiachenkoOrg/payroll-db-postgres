-- Reference data: departments, tax brackets, contribution rates, deduction types.

SELECT set_config('request.jwt.claims', '{"email":"system@acme.test"}', true);

INSERT INTO hr.department (code, name, cost_center) VALUES
    ('ENG', 'Engineering', 'CC-100'),
    ('FIN', 'Finance',     'CC-200'),
    ('SAL', 'Sales',       'CC-300'),
    ('OPS', 'Operations',  'CC-400'),
    ('HR',  'HR',          'CC-500');

INSERT INTO payroll.tax_bracket (lower_bound, upper_bound, rate) VALUES
    (0.00,    1000.00, 0.0000),
    (1000.00, 4000.00, 0.1500),
    (4000.00, NULL,    0.2500);

INSERT INTO payroll.rate_setting (code, description, rate) VALUES
    ('SOCIAL',  'Social contribution (employee share), % of gross', 0.0500),
    ('PENSION', 'Pension contribution for opted-in employees, % of gross', 0.0300);

INSERT INTO payroll.deduction_type (code, name, default_amount) VALUES
    ('HEALTH', 'Health insurance',  85.00),
    ('DENTAL', 'Dental plan',       12.50),
    ('UNION',  'Union membership',  15.00),
    ('GYM',    'Gym membership',    29.90);
