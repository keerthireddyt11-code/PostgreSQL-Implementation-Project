-- Negative tests: prove the database REJECTS bad data.
-- HOW TO RUN: highlight ONE test block (both its lines: the SET line + the INSERT), then Execute.
-- SUCCESS = a red ERROR in the Messages tab. A failed insert saves nothing.
-- Each test includes its own SET search_path so it works even when run on its own.
-- If you ever see "current transaction is aborted", run a single  ROLLBACK;  to reset.


-- TEST 1 - rating value must be 1..5. Try 7 on a real completed visit owned by the right client.
-- Expect: violates check constraint "ck_rating_value"
SET search_path = care2u;
INSERT INTO rating (visit_id, client_id, rating_value, comments, rated_at)
SELECT v.visit_id, r.client_id, 7, 'invalid rating', now()
FROM visit v
JOIN application a ON a.application_id = v.application_id
JOIN service_request r ON r.request_id = a.request_id
WHERE v.visit_status = 'completed'
  AND NOT EXISTS (SELECT 1 FROM rating rr WHERE rr.visit_id = v.visit_id)
LIMIT 1;

ROLLBACK;


-- TEST 2 - clock_out before clock_in. Expect: violates check constraint "ck_visit_clock_order"
SET search_path = care2u;
INSERT INTO visit
    (application_id, scheduled_start, scheduled_end, clock_in_at, clock_out_at,
     location_verified, visit_status, client_charge, caregiver_payout)
VALUES (
    (SELECT application_id FROM application WHERE application_status = 'accepted' LIMIT 1),
    TIMESTAMPTZ '2026-06-01 09:00+08',
    TIMESTAMPTZ '2026-06-01 12:00+08',
    TIMESTAMPTZ '2026-06-01 11:00+08',
    TIMESTAMPTZ '2026-06-01 10:00+08',
    TRUE, 'completed', 60.00, 45.00);

ROLLBACK;


-- TEST 3 - inactive caregiver 19 applies. Expect: Caregiver 19 is not active ... cannot apply
SET search_path = care2u;
INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
VALUES (
    (SELECT request_id FROM service_request WHERE request_status = 'open' LIMIT 1),
    19, 'pending', now(), NULL);

ROLLBACK;


-- TEST 4 - second accepted app on same request. Expect: duplicate key ... "uq_one_accepted_per_request"
SET search_path = care2u;
INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
VALUES (
    (SELECT request_id FROM application WHERE application_status = 'accepted' LIMIT 1),
    15, 'accepted', now(), now());

ROLLBACK;


-- TEST 5 - rate a scheduled (not completed) visit. Expect: Cannot rate visit ...: status is scheduled
SET search_path = care2u;
INSERT INTO rating (visit_id, client_id, rating_value, comments, rated_at)
SELECT v.visit_id, r.client_id, 5, 'too early', now()
FROM visit v
JOIN application a ON a.application_id = v.application_id
JOIN service_request r ON r.request_id = a.request_id
WHERE v.visit_status = 'scheduled'
LIMIT 1;

ROLLBACK;
