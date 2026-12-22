-- Task 6.6 | The client who submitted the request rates the completed visit.
-- The ownership trigger checks the visit status and the client identity.
-- The simulation places the rating ten minutes after the visit summary.

BEGIN;
SET LOCAL search_path TO care2u;

INSERT INTO rating (visit_id, client_id, rating_value, comments, rated_at)
VALUES (
    119, 22, 5,
    'The meal preparation was helpful.',
    (SELECT summary_submitted_at + INTERVAL '10 minutes' FROM visit WHERE visit_id = 119)
);

COMMIT;

-- Evidence | The requesting client's rating is linked to the completed visit.
SELECT rt.rating_id,
       sr.request_id,
       rt.visit_id,
       rt.client_id,
       v.visit_status,
       rt.rating_value,
       rt.comments,
       rt.rated_at AT TIME ZONE 'Asia/Singapore' AS rated_at_sgt
FROM care2u.rating AS rt
JOIN care2u.visit AS v USING (visit_id)
JOIN care2u.application AS a USING (application_id)
JOIN care2u.service_request AS sr USING (request_id)
WHERE rt.rating_id = currval('care2u.seq_rating_id');
