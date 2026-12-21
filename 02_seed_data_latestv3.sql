-- Sample data for Care2U. Run 01_schema.sql first (it resets ids to start at 1; this file
-- relies on that). All in one transaction, so a failure rolls back with no half-loaded data.
-- Insert order is parents before children so foreign keys and triggers are satisfied.
--
-- Booking model (FINAL): ONE request -> ONE OR MANY visits (recurring care is the real-world norm).
-- Each visit has its own status, so a single visit can be cancelled without affecting its siblings.
-- Scoped out: recurrence-rule storage and cancellation side-effects (refunds/rebooking).
-- Summary fields (care_provided etc.) now live ON the visit row (VISIT_SUMMARY was merged into VISIT).

SET search_path = care2u;

BEGIN;

-- Lookup tables
INSERT INTO service_type (service_name, description) VALUES
    ('Personal Care and Hygiene', 'Bathing, grooming, toileting assistance'),
    ('Light Housekeeping',        'Cleaning, laundry, tidying'),
    ('Meal Preparation',          'Cooking and feeding assistance'),
    ('Companionship',             'Conversation and supervision');

INSERT INTO qualification (qualification_name, description) VALUES
    ('Dementia Care',          'Experience caring for dementia patients'),
    ('Stroke Care',            'Experience with stroke rehabilitation support'),
    ('Basic Caregiving Cert',  'Baseline certification for all caregivers'),
    ('CPR Certified',          'Current CPR certification');

INSERT INTO training_programme (programme_name, is_mandatory, active_status) VALUES
    ('Foundation Caregiving',  TRUE,  'active'),
    ('Dementia Care Module',   FALSE, 'active'),
    ('Stroke Support Module',  FALSE, 'active'),
    ('Legacy First Aid',       FALSE, 'inactive');

INSERT INTO medical_condition (condition_name) VALUES
    ('Dementia'), ('Diabetes'), ('Hypertension'),
    ('Post-Stroke'), ('Arthritis'), ('Parkinsons');

-- Caregivers = person_id 1..20
INSERT INTO person (first_name, last_name, date_of_birth, phone, email)
SELECT
    (ARRAY['Wei','Mei','Siti','Raj','Aisha','Kumar','Ling','Hafiz','Devi','Chen',
           'Nurul','Arjun','Farah','Jun','Priya','Hassan','Xin','Lakshmi','Daniel','Yan'])[g],
    (ARRAY['Tan','Lim','Lee','Kumar','Rahman','Ong','Goh','Ismail','Nair','Wong',
           'Bte Yusof','Menon','Abdullah','Teo','Pillai','Said','Chua','Rao','Koh','Low'])[g],
    DATE '1985-01-01' + (g * 73),
    '9' || lpad((1000000 + g)::text, 7, '0'),
    'caregiver' || g || '@care2u.example'
FROM generate_series(1,20) AS g;

-- 16 active (trained + certified below), rest pending/suspended/inactive
INSERT INTO caregiver (person_id, caregiver_status)
SELECT g,
    CASE
        WHEN g <= 16 THEN 'active'
        WHEN g = 17   THEN 'pending'
        WHEN g = 18   THEN 'suspended'
        ELSE 'inactive'
    END
FROM generate_series(1,20) AS g;

-- Clients = person_id 21..40
INSERT INTO person (first_name, last_name, date_of_birth, phone, email)
SELECT
    (ARRAY['Grace','Benjamin','Hui','Marcus','Shanti','Edwin','Rani','Samuel','Poh','Vikram',
           'Joyce','Terence','Anita','Ryan','Mdm','Kelvin','Sarah','Gopal','Michelle','Alvin'])[g],
    (ARRAY['Ng','Sim','Zhang','Fernandez','Pillai','Toh','Das','Chong','Lim','Shah',
           'Yeo','Loh','Reddy','Tan','Devi','Ho','Koh','Krishnan','Seah','Ang'])[g],
    DATE '1970-06-01' + (g * 91),
    '8' || lpad((2000000 + g)::text, 7, '0'),
    'client' || g || '@care2u.example'
FROM generate_series(1,20) AS g;

INSERT INTO client (person_id, client_status)
SELECT 20 + g, CASE WHEN g <= 18 THEN 'active' ELSE 'inactive' END
FROM generate_series(1,20) AS g;

-- Elderly = person_id 41..70 (no email captured)
INSERT INTO person (first_name, last_name, date_of_birth, phone, email)
SELECT
    (ARRAY['Ah','Soon','Beng','Wati','Gopal','Swee','Lily','Ismail','Rukmini','Heng',
           'Ah','Choon','Devaki','Bala','Mun','Siew','Ravi','Peck','Osman','Geok',
           'Teck','Noor','Seng','Kamala','Boon','Hwee','Zhen','Ganesh','Mary','Ah'])[g],
    (ARRAY['Kow','Huat','Lian','Bte','Pillai','Kim','Tan','Bin','Nair','Lee',
           'Seng','Ngan','Devi','Murugan','Chye','Hong','Kumar','Hoon','Bin','Neo',
           'Soon','Aisha','Guan','Bai','Keng','Leng','Wei','Rao','Lim','Fatt'])[g],
    DATE '1945-01-01' + (g * 110),
    '6' || lpad((3000000 + g)::text, 7, '0'),
    NULL
FROM generate_series(1,30) AS g;

INSERT INTO elderly_person (person_id, height_cm, weight_kg, mobility_level, home_address, postal_code)
SELECT 40 + g,
    150 + (g % 25),
    50 + (g % 30),
    (ARRAY['independent','walking_aid','wheelchair','other'])[1 + (g % 4)],
    'Blk ' || (100 + g) || ' Ang Mo Kio Ave ' || (1 + g % 10) || ' #0' || (1 + g % 9) || '-' || (10 + g),
    lpad((530000 + g * 37)::text, 6, '0')
FROM generate_series(1,30) AS g;

-- One or two medical conditions per elderly
INSERT INTO elderly_condition (elderly_id, condition_id, notes)
SELECT 40 + g, 1 + (g % 6), 'Noted at intake'
FROM generate_series(1,30) AS g;

INSERT INTO elderly_condition (elderly_id, condition_id, notes)
SELECT 40 + g, 1 + ((g + 2) % 6), 'Secondary condition'
FROM generate_series(1,30) AS g
WHERE g % 2 = 0
  AND 1 + (g % 6) <> 1 + ((g + 2) % 6);

-- Authorizations: 18 active client->elderly pairs (client 20+k over elderly 40+k, k=1..18).
-- Every request below reuses one of these pairs, so the request-authorization trigger passes.
INSERT INTO client_authorization
    (client_id, elderly_id, relationship, status, can_submit_request, can_view_records, valid_from, valid_until)
SELECT 20 + g, 40 + g, 'Family', 'active', TRUE, TRUE,
       TIMESTAMPTZ '2026-01-01 00:00+08', NULL
FROM generate_series(1,18) AS g;

-- Edge case (A2): elderly 41 has a second authorized client
INSERT INTO client_authorization
    (client_id, elderly_id, relationship, status, can_submit_request, can_view_records, valid_from, valid_until)
VALUES (22, 41, 'Relative', 'active', TRUE, TRUE, TIMESTAMPTZ '2026-02-01 00:00+08', NULL);

-- Foundation (mandatory) enrolments for caregivers 1..18
INSERT INTO training_enrolment (caregiver_id, programme_id, enrolled_at, enrolment_status)
SELECT g, 1, TIMESTAMPTZ '2025-11-01 09:00+08' + (g || ' days')::interval,
       CASE WHEN g <= 16 THEN 'completed' WHEN g = 17 THEN 'enrolled' ELSE 'completed' END
FROM generate_series(1,18) AS g;

-- Assessments: 1..16 pass, 17 pending, 18 fail (statuses match caregiver_status above)
INSERT INTO assessment (enrolment_id, assessed_at, result, score)
SELECT e.enrolment_id,
       TIMESTAMPTZ '2025-11-20 10:00+08' + (e.enrolment_id || ' days')::interval,
       CASE WHEN e.caregiver_id <= 16 THEN 'pass'
            WHEN e.caregiver_id = 17 THEN 'pending'
            ELSE 'fail' END,
       CASE WHEN e.caregiver_id <= 16 THEN 70 + (e.caregiver_id % 30)
            WHEN e.caregiver_id = 17 THEN NULL
            ELSE 40 END
FROM training_enrolment e
WHERE e.programme_id = 1;

-- Edge case (A3): caregiver 5 failed then retook and passed
INSERT INTO training_enrolment (caregiver_id, programme_id, enrolled_at, enrolment_status)
VALUES (5, 2, TIMESTAMPTZ '2025-12-01 09:00+08', 'completed');
INSERT INTO assessment (enrolment_id, assessed_at, result, score)
SELECT currval('seq_enrolment_id'), TIMESTAMPTZ '2025-12-10 10:00+08', 'fail', 45;
INSERT INTO assessment (enrolment_id, assessed_at, result, score)
SELECT currval('seq_enrolment_id'), TIMESTAMPTZ '2025-12-20 10:00+08', 'pass', 82;

-- Verified certs. All active caregivers get Basic Caregiving (id 3) -> lets them pass the
-- eligibility trigger for requests that require it. Some also get Dementia/Stroke/CPR.
INSERT INTO caregiver_qualification (caregiver_id, qualification_id, obtained_on, expires_on, verification_status)
SELECT g, 3, DATE '2025-12-01', DATE '2028-12-01', 'verified'
FROM generate_series(1,16) AS g;

INSERT INTO caregiver_qualification (caregiver_id, qualification_id, obtained_on, expires_on, verification_status)
SELECT g, 1, DATE '2026-01-01', DATE '2028-01-01', 'verified'
FROM generate_series(1,16) AS g WHERE g % 2 = 1;

INSERT INTO caregiver_qualification (caregiver_id, qualification_id, obtained_on, expires_on, verification_status)
SELECT g, 2, DATE '2026-01-01', DATE '2028-01-01', 'verified'
FROM generate_series(1,16) AS g WHERE g % 3 = 0;

INSERT INTO caregiver_qualification (caregiver_id, qualification_id, obtained_on, expires_on, verification_status)
SELECT g, 4, DATE '2026-01-01', DATE '2027-06-01', 'verified'
FROM generate_series(1,16) AS g WHERE g % 4 = 0;

-- Availability slots
INSERT INTO caregiver_availability (caregiver_id, available_from, available_until)
SELECT g,
       TIMESTAMPTZ '2026-01-01 08:00+08' + (g || ' days')::interval,
       TIMESTAMPTZ '2026-12-31 18:00+08'
FROM generate_series(1,16) AS g;

-- 50 requests, dated across 2026. Statuses: 40 assigned, 6 open, 4 cancelled.
-- Each request reuses an authorized client/elderly pair (k = 1..18 cycled), so the auth trigger passes.
-- requested_start..requested_end spans the booked period (wide enough to hold a few visits).
INSERT INTO service_request
    (client_id, elderly_id, requested_start, requested_end, transfer_required, request_status, created_at, expected_payout)
SELECT
    20 + c.k,
    40 + c.k,
    TIMESTAMPTZ '2026-01-05 09:00+08' + (g || ' days')::interval * 6,
    TIMESTAMPTZ '2026-01-12 18:00+08' + (g || ' days')::interval * 6,   -- ~1 week window holds multiple visits
    (g % 5 = 0),
    CASE WHEN g <= 40 THEN 'assigned' WHEN g <= 46 THEN 'open' ELSE 'cancelled' END,
    TIMESTAMPTZ '2026-01-01 09:00+08' + (g || ' days')::interval * 6,
    40.00 + (g % 6) * 5
FROM generate_series(1,50) AS g
CROSS JOIN LATERAL (SELECT 1 + ((g - 1) % 18) AS k) c;

-- Services each request needs (1-2 each)
INSERT INTO request_service (request_id, service_type_id)
SELECT r.request_id, 1 + (r.request_id % 4)
FROM service_request r;

INSERT INTO request_service (request_id, service_type_id)
SELECT r.request_id, 1 + ((r.request_id + 1) % 4)
FROM service_request r
WHERE r.request_id % 2 = 0
  AND 1 + (r.request_id % 4) <> 1 + ((r.request_id + 1) % 4);

-- Required certs. Mandatory ones are cert 3 only, so active caregivers can satisfy them.
INSERT INTO request_qualification (request_id, qualification_id, requirement_level)
SELECT r.request_id, 3, 'mandatory'
FROM service_request r WHERE r.request_id % 2 = 0;

INSERT INTO request_qualification (request_id, qualification_id, requirement_level)
SELECT r.request_id, 1, 'preferred'
FROM service_request r WHERE r.request_id % 3 = 0;

-- Applications. Caregivers used are 1..16 (active, hold cert 3) so the eligibility trigger passes.
-- Primary app: accepted on assigned requests, pending on open ones.
INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
SELECT r.request_id,
       1 + ((r.request_id - 1) % 16),
       CASE WHEN r.request_status = 'assigned' THEN 'accepted' ELSE 'pending' END,
       r.created_at + interval '1 day',
       CASE WHEN r.request_status = 'assigned' THEN r.created_at + interval '2 days' ELSE NULL END
FROM service_request r
WHERE r.request_status IN ('assigned','open');

-- Second app (different caregiver): rejected on assigned, pending on open
INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
SELECT r.request_id,
       1 + ((r.request_id) % 16),
       CASE WHEN r.request_status = 'assigned' THEN 'rejected' ELSE 'pending' END,
       r.created_at + interval '1 day 6 hours',
       CASE WHEN r.request_status = 'assigned' THEN r.created_at + interval '2 days' ELSE NULL END
FROM service_request r
WHERE r.request_status IN ('assigned','open')
  AND 1 + ((r.request_id - 1) % 16) <> 1 + ((r.request_id) % 16);

-- Edge case (A1): replace the caregiver on request 1. End the old accepted app, accept a new one.
-- Use caregiver 3 (1 and 2 already applied to request 1) to avoid a duplicate (request, caregiver).
-- NOTE: the replacement is accepted BEFORE the visit window starts (requested_start is created+4 days),
-- so the timeline stays logical: created -> original accepted -> ended -> caregiver 3 accepted -> visits.
UPDATE application
SET application_status = 'ended', decided_at = decided_at + interval '12 hours'
WHERE request_id = 1 AND application_status = 'accepted';

INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
VALUES (1, 3, 'accepted',
        (SELECT created_at + interval '2 days'       FROM service_request WHERE request_id = 1),
        (SELECT created_at + interval '2 days 6 hours' FROM service_request WHERE request_id = 1));

-- Visits: ONE request can have ONE OR MANY visits (recurring care). The number of visits per
-- accepted/ended application varies (1, 2 or 3) by request_id, and each visit is on a different day
-- within the request's booked window. Each visit has its own status. Summary fields are filled only
-- for completed visits (they live on the visit row now - VISIT_SUMMARY was merged in).
INSERT INTO visit
    (application_id, scheduled_start, scheduled_end, clock_in_at, clock_out_at,
     location_verified, visit_status, client_charge, caregiver_payout,
     care_provided, observations, follow_up_concerns, summary_submitted_at)
SELECT
    a.application_id,
    base.sched_start,
    base.sched_start + interval '3 hours',
    -- clock times set once the caregiver has clocked out: both 'completed' AND 'awaiting_summary'
    -- (awaiting_summary = clocked out, summary not yet written). scheduled/cancelled stay NULL.
    CASE WHEN v.status IN ('completed','awaiting_summary') THEN base.sched_start + interval '5 minutes' END,
    CASE WHEN v.status IN ('completed','awaiting_summary') THEN base.sched_start + interval '2 hours 55 minutes' END,
    CASE WHEN v.status IN ('completed','awaiting_summary') THEN TRUE END,
    v.status,
    -- charges settled once the visit is completed
    CASE WHEN v.status = 'completed' THEN 60.00 + (a.application_id % 5) * 5 END,
    CASE WHEN v.status = 'completed' THEN 45.00 + (a.application_id % 5) * 4 END,
    -- summary fields: present only for completed visits (awaiting_summary has clocked out but not yet written one)
    CASE WHEN v.status = 'completed' THEN 'Assisted with personal care and meals.' END,
    CASE WHEN v.status = 'completed' AND v.n % 2 = 0 THEN 'Client in good spirits.'
         WHEN v.status = 'completed' THEN 'No issues noted.' END,
    CASE WHEN v.status = 'completed' AND v.n % 3 = 0 THEN 'Monitor appetite.' END,
    CASE WHEN v.status = 'completed' THEN base.sched_start + interval '3 hours 20 minutes' END
FROM application a
JOIN service_request r ON r.request_id = a.request_id
CROSS JOIN LATERAL (
    -- how many visits this booking has: request 1 shows the cancel-sibling example (3 visits);
    -- others get 2, 3 or 4 based on request_id so there's a realistic mix of recurring bookings
    -- (and a few single-visit ones). Tuned so total visits comfortably clears the 100 minimum.
    SELECT generate_series(1, CASE
        WHEN a.request_id = 1 THEN 3
        WHEN a.request_id % 5 = 0 THEN 1          -- some single-visit bookings
        WHEN a.request_id % 3 = 0 THEN 4
        WHEN a.request_id % 2 = 0 THEN 3
        ELSE 3
    END) AS n
) cnt
CROSS JOIN LATERAL (
    SELECT r.requested_start + ((cnt.n - 1) || ' days')::interval AS sched_start
) base
CROSS JOIN LATERAL (
    -- per-visit status. Request 1 demonstrates: one visit CANCELLED while its siblings proceed.
    -- Most earlier visits in a booking are completed; later ones may be scheduled/awaiting/cancelled.
    SELECT cnt.n AS n, CASE
        WHEN a.request_id = 1 AND cnt.n = 2 THEN 'cancelled'      -- the cancelled sibling
        WHEN a.request_id = 1                THEN 'completed'     -- siblings still done
        WHEN cnt.n = 1                       THEN 'completed'
        WHEN cnt.n = 2                       THEN 'completed'
        WHEN cnt.n = 3 AND a.request_id % 7 = 0 THEN 'awaiting_summary'
        WHEN cnt.n = 3                       THEN 'completed'
        WHEN cnt.n = 4 AND a.request_id % 4 = 0 THEN 'cancelled'
        WHEN cnt.n = 4                       THEN 'scheduled'
        ELSE 'scheduled'
    END AS status
) v
WHERE a.application_status IN ('accepted','ended');

-- Ratings on completed visits by the owning client (trigger enforces both). ~20% left unrated.
INSERT INTO rating (visit_id, client_id, rating_value, comments, rated_at)
SELECT v.visit_id,
       r.client_id,
       1 + (v.visit_id % 5),
       CASE WHEN v.visit_id % 3 = 0 THEN 'Very satisfied.' ELSE 'Good service.' END,
       v.clock_out_at + interval '1 day'
FROM visit v
JOIN application a ON a.application_id = v.application_id
JOIN service_request r ON r.request_id = a.request_id
WHERE v.visit_status = 'completed'
  AND v.visit_id % 5 <> 0;

-- Preferred caregivers
INSERT INTO preferred_caregiver (client_id, caregiver_id, designated_at)
SELECT 20 + g, 1 + ((g - 1) % 16), TIMESTAMPTZ '2026-03-01 09:00+08' + (g || ' days')::interval
FROM generate_series(1,12) AS g;

-- Move each sequence past the data so later inserts (Member 4) don't reuse an id
SELECT setval('seq_person_id',                 (SELECT max(person_id)                  FROM person));
SELECT setval('seq_authorization_id',          (SELECT max(authorization_id)           FROM client_authorization));
SELECT setval('seq_programme_id',              (SELECT max(programme_id)               FROM training_programme));
SELECT setval('seq_enrolment_id',              (SELECT max(enrolment_id)               FROM training_enrolment));
SELECT setval('seq_assessment_id',             (SELECT max(assessment_id)              FROM assessment));
SELECT setval('seq_qualification_id',          (SELECT max(qualification_id)           FROM qualification));
SELECT setval('seq_caregiver_qualification_id',(SELECT max(caregiver_qualification_id) FROM caregiver_qualification));
SELECT setval('seq_availability_id',           (SELECT max(availability_id)            FROM caregiver_availability));
SELECT setval('seq_request_id',                (SELECT max(request_id)                 FROM service_request));
SELECT setval('seq_service_type_id',           (SELECT max(service_type_id)            FROM service_type));
SELECT setval('seq_application_id',            (SELECT max(application_id)             FROM application));
SELECT setval('seq_visit_id',                  (SELECT max(visit_id)                   FROM visit));
SELECT setval('seq_rating_id',                 (SELECT max(rating_id)                  FROM rating));
SELECT setval('seq_condition_id',              (SELECT max(condition_id)               FROM medical_condition));

COMMIT;
