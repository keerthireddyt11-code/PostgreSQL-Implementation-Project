-- Task 6.3 | The requesting client accepts a pending application.
-- For this demonstration, acceptance also schedules the first visit
-- for the existing requested time window.

BEGIN;
SET LOCAL search_path TO care2u;

DO $accept$
DECLARE
    requesting_client_id CONSTANT BIGINT := 22;
    target_request_id CONSTANT BIGINT := 51;
    target_application_id CONSTANT BIGINT := 94;
    first_visit_start TIMESTAMPTZ;
    first_visit_end TIMESTAMPTZ;
BEGIN
    -- Confirm ownership and lock the request before changing the application.
    SELECT requested_start, requested_end
    INTO first_visit_start, first_visit_end
    FROM service_request
    WHERE request_id = target_request_id
      AND client_id = requesting_client_id
      AND request_status = 'open'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Request % must be open and owned by client %',
            target_request_id, requesting_client_id;
    END IF;

    UPDATE application
    SET application_status = 'accepted', decided_at = CURRENT_TIMESTAMP
    WHERE application_id = target_application_id
      AND request_id = target_request_id
      AND application_status = 'pending';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Application % must be pending for request %',
            target_application_id, target_request_id;
    END IF;

    UPDATE service_request
    SET request_status = 'assigned'
    WHERE request_id = target_request_id;

    INSERT INTO visit (application_id, scheduled_start, scheduled_end, visit_status)
    VALUES (target_application_id, first_visit_start, first_visit_end, 'scheduled');
END;
$accept$;

COMMIT;

-- Evidence | Acceptance, request assignment, and visit scheduling were committed together.
SELECT r.request_id,
       r.client_id,
       r.request_status,
       a.application_id,
       a.caregiver_id,
       a.application_status,
       v.visit_id,
       v.visit_status
FROM care2u.visit AS v
JOIN care2u.application AS a USING (application_id)
JOIN care2u.service_request AS r USING (request_id)
WHERE v.visit_id = currval('care2u.seq_visit_id');
