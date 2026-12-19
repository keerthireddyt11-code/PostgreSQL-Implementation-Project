-- Task 6.4b | The assigned caregiver clocks out of an in-progress visit.
-- The simulated clock-out time is later than the saved clock-in.

BEGIN;
SET LOCAL search_path TO care2u;

DO $clock_out$
DECLARE
    target_visit_id CONSTANT BIGINT := 118;
    acting_caregiver_id CONSTANT BIGINT := 5;
    simulated_clock_out CONSTANT TIMESTAMPTZ := TIMESTAMPTZ '2026-12-16 10:55:00+08';
BEGIN
    UPDATE visit AS v
    SET clock_out_at = simulated_clock_out,
        visit_status = 'awaiting_summary'
    FROM application AS a
    WHERE v.visit_id = target_visit_id
      AND v.application_id = a.application_id
      AND a.caregiver_id = acting_caregiver_id
      AND a.application_status = 'accepted'
      AND v.visit_status = 'in_progress'
      AND v.location_verified IS TRUE
      AND v.clock_in_at < simulated_clock_out
      AND v.clock_out_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Visit % needs an earlier verified clock-in by caregiver % and must still be in progress',
            target_visit_id, acting_caregiver_id;
    END IF;
END;
$clock_out$;

COMMIT;

-- Evidence | The two timestamps determine the duration. The visit awaits its summary.
SELECT v.visit_id,
       a.caregiver_id,
       v.clock_in_at AT TIME ZONE 'Asia/Singapore' AS clock_in_sgt,
       v.clock_out_at AT TIME ZONE 'Asia/Singapore' AS clock_out_sgt,
       ROUND(d.duration_hours * 60, 0) AS duration_minutes,
       v.visit_status
FROM care2u.visit AS v
JOIN care2u.application AS a USING (application_id)
JOIN care2u.v_visit_duration AS d USING (visit_id)
WHERE v.visit_id = 118;
