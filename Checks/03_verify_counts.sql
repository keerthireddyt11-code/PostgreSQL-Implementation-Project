-- Row counts for every table (Task 5 deliverable: records pre-loaded in each table).
-- Run after 01 + 02. Screenshot the whole result grid.

SET search_path = care2u;

SELECT 'person'                  AS table_name, count(*) AS row_count FROM person
UNION ALL SELECT 'client',                  count(*) FROM client
UNION ALL SELECT 'elderly_person',          count(*) FROM elderly_person
UNION ALL SELECT 'caregiver',               count(*) FROM caregiver
UNION ALL SELECT 'client_authorization',    count(*) FROM client_authorization
UNION ALL SELECT 'preferred_caregiver',     count(*) FROM preferred_caregiver
UNION ALL SELECT 'training_programme',      count(*) FROM training_programme
UNION ALL SELECT 'training_enrolment',      count(*) FROM training_enrolment
UNION ALL SELECT 'assessment',              count(*) FROM assessment
UNION ALL SELECT 'qualification',           count(*) FROM qualification
UNION ALL SELECT 'caregiver_qualification', count(*) FROM caregiver_qualification
UNION ALL SELECT 'caregiver_availability',  count(*) FROM caregiver_availability
UNION ALL SELECT 'service_type',            count(*) FROM service_type
UNION ALL SELECT 'service_request',         count(*) FROM service_request
UNION ALL SELECT 'request_service',         count(*) FROM request_service
UNION ALL SELECT 'request_qualification',   count(*) FROM request_qualification
UNION ALL SELECT 'application',             count(*) FROM application
UNION ALL SELECT 'visit',                   count(*) FROM visit
UNION ALL SELECT 'visit_summary',           count(*) FROM visit_summary
UNION ALL SELECT 'rating',                  count(*) FROM rating
UNION ALL SELECT 'medical_condition',       count(*) FROM medical_condition
UNION ALL SELECT 'elderly_condition',       count(*) FROM elderly_condition
ORDER BY table_name;
