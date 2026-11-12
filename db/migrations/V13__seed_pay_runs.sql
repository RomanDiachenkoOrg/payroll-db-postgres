-- Pay runs: September and October 2026 are paid, November 2026 is still a draft.

SELECT set_config('request.jwt.claims', '{"email":"admin@acme.test"}', true);

INSERT INTO payroll.pay_run (period_start, period_end, pay_date, notes, created_by)
VALUES ('2026-09-01', '2026-09-30', '2026-09-30', 'September 2026 payroll', 'admin@acme.test'),
       ('2026-10-01', '2026-10-31', '2026-10-30', 'October 2026 payroll',   'admin@acme.test'),
       ('2026-11-01', '2026-11-30', '2026-11-30', 'November 2026 payroll',  'admin@acme.test');

DO $$
DECLARE
    r record;
BEGIN
    FOR r IN SELECT id, pay_date FROM payroll.pay_run WHERE period_end < date '2026-11-01' ORDER BY period_start LOOP
        PERFORM payroll.calculate_pay_run(r.id);
        PERFORM payroll.approve_pay_run(r.id);
        PERFORM payroll.mark_pay_run_paid(r.id);

        -- back-date the workflow timestamps to the actual payroll dates
        -- (paid runs are locked, so bypass the guard trigger for this one-off fix-up)
        SET LOCAL session_replication_role = replica;
        UPDATE payroll.pay_run
           SET calculated_at = r.pay_date - interval '3 days' + interval '10 hours',
               approved_at   = r.pay_date - interval '2 days' + interval '15 hours',
               paid_at       = r.pay_date + interval '9 hours'
         WHERE id = r.id;
        SET LOCAL session_replication_role = origin;
    END LOOP;
END;
$$;
