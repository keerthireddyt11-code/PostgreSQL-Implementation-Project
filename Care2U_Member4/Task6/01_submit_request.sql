-- Task 6.1 | An authorised client submits a service request.
-- The sample data authorises client 22 to submit requests for care recipient 42.
-- The simulated visit is planned for the following day, 09:00 to 11:00 Singapore time.
-- SGD 55.00 is an illustrative estimate per visit.

BEGIN;
SET LOCAL search_path TO care2u;
SET LOCAL TIME ZONE 'Asia/Singapore';

WITH planned_visit AS (
    SELECT (CURRENT_DATE + 1 + TIME '09:00')::TIMESTAMPTZ AS starts_at
)
INSERT INTO service_request (
    client_id, elderly_id, requested_start, requested_end,
    transfer_required, request_status, expected_payout
)
SELECT 22, 42, starts_at, starts_at + INTERVAL '2 hours', FALSE, 'open', 55.00
FROM planned_visit;

-- currval returns the request ID generated in this database session.
INSERT INTO request_service (request_id, service_type_id)
VALUES (
    currval('care2u.seq_request_id'),
    (SELECT service_type_id FROM service_type WHERE service_name = 'Meal Preparation')
);

INSERT INTO request_qualification (request_id, qualification_id, requirement_level)
VALUES (
    currval('care2u.seq_request_id'),
    (SELECT qualification_id FROM qualification WHERE qualification_name = 'Basic Caregiving Cert'),
    'mandatory'
);

COMMIT;

-- Evidence | Show that the request and both linked records were saved.
SELECT r.request_id,
       r.client_id,
       r.elderly_id,
       r.request_status,
       s.service_name,
       q.qualification_name,
       rq.requirement_level,
       r.expected_payout,
       r.requested_start AT TIME ZONE 'Asia/Singapore' AS requested_start_sgt
FROM care2u.service_request AS r
JOIN care2u.request_service AS rs USING (request_id)
JOIN care2u.service_type AS s USING (service_type_id)
JOIN care2u.request_qualification AS rq USING (request_id)
JOIN care2u.qualification AS q USING (qualification_id)
WHERE r.request_id = currval('care2u.seq_request_id');
