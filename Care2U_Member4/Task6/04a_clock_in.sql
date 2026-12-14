-- Task 6.4a | The assigned caregiver clocks in to a scheduled visit.
-- The timestamp and successful location result are simulated inputs
-- from the mobile application for the database demonstration.

BEGIN;
SET LOCAL search_path TO care2u;

DO $clock_in$
DECLARE
    target_visit_id CONSTANT BIGINT := 118;
    acting_caregiver_id CONSTANT BIGINT := 5;
    simulated_clock_in CONSTANT TIMESTAMPTZ := TIMESTAMPTZ '2026-12-16 09:05:00+08';
    verified_at_service_location CONSTANT BOOLEAN := TRUE;
BEGIN
    -- The database constraint requires location_verified = TRUE when clock-in is recorded.
    UPDATE visit AS v
    SET clock_in_at = simulated_clock_in,
        location_verified = verified_at_service_location,
        visit_status = 'in_progress'
    FROM application AS a
    WHERE v.visit_id = target_visit_id
      AND v.application_id = a.application_id
      AND a.caregiver_id = acting_caregiver_id
      AND a.application_status = 'accepted'
      AND v.visit_status = 'scheduled'
      AND v.clock_in_at IS NULL
      AND v.clock_out_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Visit % must be an unstarted, scheduled visit assigned to caregiver %',
            target_visit_id, acting_caregiver_id;
    END IF;
END;
$clock_in$;

COMMIT;

-- Evidence | A verified clock-in advances the visit to in_progress.
SELECT v.visit_id,
       a.caregiver_id,
       v.location_verified,
       v.clock_in_at AT TIME ZONE 'Asia/Singapore' AS clock_in_sgt,
       v.clock_out_at AT TIME ZONE 'Asia/Singapore' AS clock_out_sgt,
       v.visit_status
FROM care2u.visit AS v
JOIN care2u.application AS a USING (application_id)
WHERE v.visit_id = 118;
