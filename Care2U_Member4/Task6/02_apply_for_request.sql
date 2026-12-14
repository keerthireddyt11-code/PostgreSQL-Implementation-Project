-- Task 6.2 | An eligible caregiver applies for an open request.
-- Request 51 was created in Task 6.1. Sample caregiver 5 is active and
-- holds the verified Basic Caregiving Cert required by the request.

BEGIN;
SET LOCAL search_path TO care2u;

DO $apply$
DECLARE
    target_request_id CONSTANT BIGINT := 51;
    applicant_id CONSTANT BIGINT := 5;
BEGIN
    -- Lock the request so it cannot be assigned or cancelled during submission.
    PERFORM 1
    FROM service_request
    WHERE request_id = target_request_id AND request_status = 'open'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Service request % must exist and be open', target_request_id;
    END IF;

    -- The eligibility trigger checks active status and all mandatory qualifications.
    INSERT INTO application (request_id, caregiver_id, application_status, applied_at)
    VALUES (target_request_id, applicant_id, 'pending', CURRENT_TIMESTAMP);
END;
$apply$;

COMMIT;

-- Evidence | The application is pending and the request remains open.
SELECT a.application_id,
       a.request_id,
       a.caregiver_id,
       c.caregiver_status,
       a.application_status,
       r.request_status,
       a.decided_at
FROM care2u.application AS a
JOIN care2u.service_request AS r USING (request_id)
JOIN care2u.caregiver AS c ON c.person_id = a.caregiver_id
WHERE a.application_id = currval('care2u.seq_application_id');
