-- Task 6.5 | The assigned caregiver records the care provided and completes the visit.
-- The summary and the status update are committed together.

BEGIN;
SET LOCAL search_path TO care2u;

DO $submit_summary$
DECLARE
    target_visit_id CONSTANT BIGINT := 118;
    acting_caregiver_id CONSTANT BIGINT := 5;
    recorded_clock_out TIMESTAMPTZ;
BEGIN
    -- Lock the visit and confirm that the caregiver has finished the recorded visit.
    SELECT v.clock_out_at
    INTO recorded_clock_out
    FROM visit AS v
    JOIN application AS a USING (application_id)
    WHERE v.visit_id = target_visit_id
      AND a.caregiver_id = acting_caregiver_id
      AND a.application_status = 'accepted'
      AND v.visit_status = 'awaiting_summary'
      AND v.location_verified IS TRUE
      AND v.clock_out_at > v.clock_in_at
    FOR UPDATE OF v;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Visit % must have a verified clock-in and clock-out and be awaiting a summary from caregiver %',
            target_visit_id, acting_caregiver_id;
    END IF;

    INSERT INTO visit_summary (visit_id, care_provided, observations, follow_up_concerns, submitted_at)
    VALUES (
        target_visit_id,
        'Prepared and served a meal.',
        'Recipient ate without assistance.',
        'No follow-up concerns recorded.',
        recorded_clock_out + INTERVAL '5 minutes'
    );

    UPDATE visit
    SET visit_status = 'completed'
    WHERE visit_id = target_visit_id;
END;
$submit_summary$;

COMMIT;

-- Evidence | The completed visit has its matching summary.
SELECT v.visit_id,
       a.caregiver_id,
       v.visit_status,
       s.care_provided,
       s.observations,
       s.follow_up_concerns,
       s.submitted_at AT TIME ZONE 'Asia/Singapore' AS submitted_at_sgt
FROM care2u.visit AS v
JOIN care2u.application AS a USING (application_id)
JOIN care2u.visit_summary AS s USING (visit_id)
WHERE v.visit_id = 118;
