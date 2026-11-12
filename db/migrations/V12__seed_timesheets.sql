-- Weekly timesheets for hourly staff, September - November 2026.

SELECT set_config('request.jwt.claims', '{"email":"admin@acme.test"}', true);

CREATE TEMP TABLE seed_timesheet ON COMMIT DROP AS
SELECT e.id AS employee_id,
       e.employee_no,
       d.code AS dept_code,
       right(e.employee_no, 2)::int AS n,
       w.week_start::date AS week_start,
       (row_number() OVER (PARTITION BY e.id ORDER BY w.week_start))::int AS w,
       CASE
           WHEN w.week_start < date '2026-11-02' THEN 'approved'
           WHEN w.week_start = date '2026-11-02' THEN
               CASE e.employee_no WHEN 'E0015' THEN 'submitted'
                                  WHEN 'E0021' THEN 'rejected'
                                  ELSE 'approved' END
           ELSE
               CASE e.employee_no WHEN 'E0005' THEN 'draft'
                                  WHEN 'E0007' THEN 'submitted'
                                  WHEN 'E0019' THEN 'submitted'
                                  WHEN 'E0020' THEN 'draft'
                                  WHEN 'E0024' THEN 'submitted'
               END
       END AS target_status
  FROM hr.employee e
  JOIN hr.department d ON d.id = e.department_id
 CROSS JOIN generate_series(date '2026-09-07', date '2026-11-09', interval '7 days') AS w(week_start)
 WHERE e.employment_type = 'hourly'
   AND e.status = 'active';

DELETE FROM seed_timesheet WHERE target_status IS NULL;

INSERT INTO payroll.timesheet (employee_id, week_start, status, created_at)
SELECT employee_id, week_start, 'draft', week_start + interval '9 hours'
  FROM seed_timesheet
 ORDER BY week_start, employee_id;

INSERT INTO payroll.timesheet_entry (timesheet_id, day_index, hours)
SELECT t.id, dd.day_index,
       CASE
           WHEN dd.day_index <= 4 THEN
               8 + CASE WHEN (s.n * 3 + s.w + dd.day_index) % 6 = 0 THEN 2.5
                        WHEN (s.n + s.w * 2 + dd.day_index) % 9 = 0 THEN -2
                        ELSE 0 END
           WHEN dd.day_index = 5 AND s.dept_code = 'OPS' AND s.w % 2 = 0 THEN 5
           ELSE 0
       END
  FROM seed_timesheet s
  JOIN payroll.timesheet t ON t.employee_id = s.employee_id AND t.week_start = s.week_start
 CROSS JOIN generate_series(0, 6) AS dd(day_index);

UPDATE payroll.timesheet t
   SET status = 'submitted',
       submitted_at = t.week_start + interval '4 days 17 hours'
  FROM seed_timesheet s
 WHERE t.employee_id = s.employee_id AND t.week_start = s.week_start
   AND s.target_status IN ('submitted', 'approved', 'rejected');

UPDATE payroll.timesheet t
   SET status = 'approved',
       decided_at = t.week_start + interval '7 days 10 hours',
       decided_by = CASE WHEN s.dept_code = 'ENG' THEN 'manager@acme.test' ELSE 'admin@acme.test' END
  FROM seed_timesheet s
 WHERE t.employee_id = s.employee_id AND t.week_start = s.week_start
   AND s.target_status = 'approved';

UPDATE payroll.timesheet t
   SET status = 'rejected',
       decided_at = t.week_start + interval '7 days 11 hours',
       decided_by = 'admin@acme.test',
       reject_reason = 'Saturday shift was not scheduled - please correct the hours'
  FROM seed_timesheet s
 WHERE t.employee_id = s.employee_id AND t.week_start = s.week_start
   AND s.target_status = 'rejected';
