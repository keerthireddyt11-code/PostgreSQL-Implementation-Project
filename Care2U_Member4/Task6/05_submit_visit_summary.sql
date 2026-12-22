-- Task 6.5 | The assigned caregiver records the care provided and completes the visit.
-- The simulation submits the summary five minutes after the recorded clock-out.

BEGIN;
SET LOCAL search_path TO care2u;

DO $submit_summary$
DECLARE
    target_visit_id CONSTANT BIGINT := 119;
    acting_caregiver_id CONSTANT BIGINT := 5;
BEGIN
    UPDATE visit AS v
    SET care_provided = 'Prepared and served a meal.',
        observations = 'Recipient ate without assistance.',
        follow_up_concerns = 'No follow-up concerns recorded.',
        summary_submitted_at = v.clock_out_at + INTERVAL '5 minutes',
        visit_status = 'completed'
    FROM application AS a
    WHERE v.visit_id = target_visit_id
      AND v.application_id = a.application_id
      AND a.caregiver_id = acting_caregiver_id
      AND a.application_status = 'accepted'
      AND v.visit_status = 'awaiting_summary'
      AND v.location_verified IS TRUE
      AND v.clock_out_at > v.clock_in_at;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Visit % must have a verified clock-in and clock-out and be awaiting a summary from caregiver %',
            target_visit_id, acting_caregiver_id;
    END IF;
END;
$submit_summary$;

COMMIT;

-- Evidence | Show the summary fields on the completed visit.
SELECT v.visit_id,
       a.caregiver_id,
       v.visit_status,
       v.care_provided,
       v.observations,
       v.follow_up_concerns,
       v.summary_submitted_at AT TIME ZONE 'Asia/Singapore' AS submitted_at_sgt
FROM care2u.visit AS v
JOIN care2u.application AS a USING (application_id)
WHERE v.visit_id = 119;
