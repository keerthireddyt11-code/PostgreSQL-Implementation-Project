-- NOTE (me): this file = the empty structure (tables + rules). Data goes in file 2.
-- Runs top to bottom. Line 1 wipes the old care2u schema so I can re-run cleanly.
-- Order matters: parent tables first, then children that point to them.

DROP SCHEMA IF EXISTS care2u CASCADE;
CREATE SCHEMA care2u;
SET search_path = care2u;

-- Sequences = auto number generators for the id columns (1,2,3...). Nothing to explain in defence
-- beyond "brief asked for sequences; OWNED BY ties each to its table so they drop together".
CREATE SEQUENCE seq_person_id;
CREATE SEQUENCE seq_authorization_id;
CREATE SEQUENCE seq_programme_id;
CREATE SEQUENCE seq_enrolment_id;
CREATE SEQUENCE seq_assessment_id;
CREATE SEQUENCE seq_qualification_id;
CREATE SEQUENCE seq_caregiver_qualification_id;
CREATE SEQUENCE seq_availability_id;
CREATE SEQUENCE seq_request_id;
CREATE SEQUENCE seq_service_type_id;
CREATE SEQUENCE seq_application_id;
CREATE SEQUENCE seq_visit_id;
CREATE SEQUENCE seq_rating_id;
CREATE SEQUENCE seq_condition_id;

-- NOTE (me): the clever bit. PERSON holds the human. CLIENT/ELDERLY_PERSON/CAREGIVER
-- reuse the SAME person_id, so one person can be more than one role without copying their
-- name. email is UNIQUE but can be blank (not an alternate key, since blanks allowed).
-- Person and role subtypes (CLIENT, ELDERLY_PERSON, CAREGIVER share person_id as PK = FK)
CREATE TABLE person (
    person_id     BIGINT       NOT NULL DEFAULT nextval('seq_person_id'),
    first_name    VARCHAR(100) NOT NULL,
    last_name     VARCHAR(100) NOT NULL,
    date_of_birth DATE         NOT NULL,
    phone         VARCHAR(20),
    email         VARCHAR(255),
    CONSTRAINT pk_person PRIMARY KEY (person_id),
    CONSTRAINT uq_person_email UNIQUE (email),
    CONSTRAINT ck_person_dob_past CHECK (date_of_birth <= CURRENT_DATE)
);
ALTER SEQUENCE seq_person_id OWNED BY person.person_id;

CREATE TABLE client (
    person_id     BIGINT      NOT NULL,
    client_status VARCHAR(10) NOT NULL,
    CONSTRAINT pk_client PRIMARY KEY (person_id),
    CONSTRAINT fk_client_person FOREIGN KEY (person_id) REFERENCES person (person_id),
    CONSTRAINT ck_client_status CHECK (client_status IN ('active','inactive'))
);

CREATE TABLE elderly_person (
    person_id      BIGINT       NOT NULL,
    height_cm      NUMERIC(5,2),
    weight_kg      NUMERIC(5,2),
    mobility_level VARCHAR(15)  NOT NULL,
    home_address   TEXT         NOT NULL,
    postal_code    VARCHAR(6),
    CONSTRAINT pk_elderly_person PRIMARY KEY (person_id),
    CONSTRAINT fk_elderly_person FOREIGN KEY (person_id) REFERENCES person (person_id),
    CONSTRAINT ck_elderly_mobility CHECK (mobility_level IN ('independent','walking_aid','wheelchair','other')),
    CONSTRAINT ck_elderly_height CHECK (height_cm IS NULL OR height_cm > 0),
    CONSTRAINT ck_elderly_weight CHECK (weight_kg IS NULL OR weight_kg > 0)
);

CREATE TABLE caregiver (
    person_id        BIGINT      NOT NULL,
    caregiver_status VARCHAR(10) NOT NULL,
    CONSTRAINT pk_caregiver PRIMARY KEY (person_id),
    CONSTRAINT fk_caregiver_person FOREIGN KEY (person_id) REFERENCES person (person_id),
    CONSTRAINT ck_caregiver_status CHECK (caregiver_status IN ('pending','active','suspended','inactive'))
);

-- NOTE (me): who is allowed to act for an elderly person. A client needs an active
-- authorization (with can_submit_request) before they can raise a request. PDPA-ish.
-- Client authorization over a care recipient, and client-preferred caregivers
CREATE TABLE client_authorization (
    authorization_id   BIGINT      NOT NULL DEFAULT nextval('seq_authorization_id'),
    client_id          BIGINT      NOT NULL,
    elderly_id         BIGINT      NOT NULL,
    relationship       VARCHAR(50) NOT NULL,
    status             VARCHAR(10) NOT NULL,
    can_submit_request BOOLEAN     NOT NULL,
    can_view_records   BOOLEAN     NOT NULL,
    valid_from         TIMESTAMPTZ NOT NULL,
    valid_until        TIMESTAMPTZ,
    CONSTRAINT pk_client_authorization PRIMARY KEY (authorization_id),
    CONSTRAINT fk_cauth_client  FOREIGN KEY (client_id)  REFERENCES client (person_id),
    CONSTRAINT fk_cauth_elderly FOREIGN KEY (elderly_id) REFERENCES elderly_person (person_id),
    CONSTRAINT ck_cauth_status CHECK (status IN ('pending','active','revoked','expired')),
    CONSTRAINT ck_cauth_validity CHECK (valid_until IS NULL OR valid_until > valid_from)
);
ALTER SEQUENCE seq_authorization_id OWNED BY client_authorization.authorization_id;

CREATE TABLE preferred_caregiver (
    client_id     BIGINT      NOT NULL,
    caregiver_id  BIGINT      NOT NULL,
    designated_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_preferred_caregiver PRIMARY KEY (client_id, caregiver_id),
    CONSTRAINT fk_pref_client    FOREIGN KEY (client_id)    REFERENCES client (person_id),
    CONSTRAINT fk_pref_caregiver FOREIGN KEY (caregiver_id) REFERENCES caregiver (person_id)
);

-- NOTE (me): how a caregiver becomes allowed to work. Enrol in a programme -> take an
-- assessment (pass/fail). Separately, caregiver_qualification = certs they hold (verified,
-- can expire). availability = their free time slots. is_mandatory flags must-have programmes.
-- Training programmes, enrolments and assessments
CREATE TABLE training_programme (
    programme_id   BIGINT       NOT NULL DEFAULT nextval('seq_programme_id'),
    programme_name VARCHAR(150) NOT NULL,
    is_mandatory   BOOLEAN      NOT NULL,
    active_status  VARCHAR(10)  NOT NULL,
    CONSTRAINT pk_training_programme PRIMARY KEY (programme_id),
    CONSTRAINT ak_programme_name UNIQUE (programme_name),
    CONSTRAINT ck_programme_active CHECK (active_status IN ('active','inactive'))
);
ALTER SEQUENCE seq_programme_id OWNED BY training_programme.programme_id;

CREATE TABLE qualification (
    qualification_id   BIGINT       NOT NULL DEFAULT nextval('seq_qualification_id'),
    qualification_name VARCHAR(150) NOT NULL,
    description        TEXT,
    CONSTRAINT pk_qualification PRIMARY KEY (qualification_id),
    CONSTRAINT ak_qualification_name UNIQUE (qualification_name)
);
ALTER SEQUENCE seq_qualification_id OWNED BY qualification.qualification_id;

CREATE TABLE training_enrolment (
    enrolment_id     BIGINT      NOT NULL DEFAULT nextval('seq_enrolment_id'),
    caregiver_id     BIGINT      NOT NULL,
    programme_id     BIGINT      NOT NULL,
    enrolled_at      TIMESTAMPTZ NOT NULL,
    enrolment_status VARCHAR(10) NOT NULL,
    CONSTRAINT pk_training_enrolment PRIMARY KEY (enrolment_id),
    CONSTRAINT fk_enrol_caregiver FOREIGN KEY (caregiver_id) REFERENCES caregiver (person_id),
    CONSTRAINT fk_enrol_programme FOREIGN KEY (programme_id) REFERENCES training_programme (programme_id),
    CONSTRAINT ck_enrol_status CHECK (enrolment_status IN ('enrolled','completed','withdrawn'))
);
ALTER SEQUENCE seq_enrolment_id OWNED BY training_enrolment.enrolment_id;

CREATE TABLE assessment (
    assessment_id BIGINT      NOT NULL DEFAULT nextval('seq_assessment_id'),
    enrolment_id  BIGINT      NOT NULL,
    assessed_at   TIMESTAMPTZ NOT NULL,
    result        VARCHAR(10) NOT NULL,
    score         NUMERIC(5,2),
    CONSTRAINT pk_assessment PRIMARY KEY (assessment_id),
    CONSTRAINT fk_assess_enrol FOREIGN KEY (enrolment_id) REFERENCES training_enrolment (enrolment_id),
    CONSTRAINT ck_assess_result CHECK (result IN ('pass','fail','pending')),
    CONSTRAINT ck_assess_score CHECK (score IS NULL OR (score >= 0 AND score <= 100))
);
ALTER SEQUENCE seq_assessment_id OWNED BY assessment.assessment_id;

CREATE TABLE caregiver_qualification (
    caregiver_qualification_id BIGINT      NOT NULL DEFAULT nextval('seq_caregiver_qualification_id'),
    caregiver_id               BIGINT      NOT NULL,
    qualification_id           BIGINT      NOT NULL,
    obtained_on                DATE        NOT NULL,
    expires_on                 DATE,
    verification_status        VARCHAR(10) NOT NULL,
    CONSTRAINT pk_caregiver_qualification PRIMARY KEY (caregiver_qualification_id),
    CONSTRAINT fk_cq_caregiver     FOREIGN KEY (caregiver_id)     REFERENCES caregiver (person_id),
    CONSTRAINT fk_cq_qualification FOREIGN KEY (qualification_id) REFERENCES qualification (qualification_id),
    CONSTRAINT ck_cq_verification CHECK (verification_status IN ('pending','verified','rejected','expired')),
    CONSTRAINT ck_cq_expiry CHECK (expires_on IS NULL OR expires_on >= obtained_on),
    CONSTRAINT ak_cq_caregiver_qual UNIQUE (caregiver_id, qualification_id)
);
ALTER SEQUENCE seq_caregiver_qualification_id OWNED BY caregiver_qualification.caregiver_qualification_id;

CREATE TABLE caregiver_availability (
    availability_id BIGINT      NOT NULL DEFAULT nextval('seq_availability_id'),
    caregiver_id    BIGINT      NOT NULL,
    available_from  TIMESTAMPTZ NOT NULL,
    available_until TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_caregiver_availability PRIMARY KEY (availability_id),
    CONSTRAINT fk_avail_caregiver FOREIGN KEY (caregiver_id) REFERENCES caregiver (person_id),
    CONSTRAINT ck_avail_window CHECK (available_until > available_from)
);
ALTER SEQUENCE seq_availability_id OWNED BY caregiver_availability.availability_id;

-- NOTE (me): the core job flow. A client raises a service_request for an elderly person.
-- request_service = which services it needs. request_qualification = which certs it needs
-- (mandatory/preferred). expected_payout = the quote shown on the job board, PER VISIT.
-- Service types, requests, and request-to-service / request-to-qualification links
CREATE TABLE service_type (
    service_type_id BIGINT       NOT NULL DEFAULT nextval('seq_service_type_id'),
    service_name    VARCHAR(100) NOT NULL,
    description     TEXT,
    CONSTRAINT pk_service_type PRIMARY KEY (service_type_id),
    CONSTRAINT ak_service_name UNIQUE (service_name)
);
ALTER SEQUENCE seq_service_type_id OWNED BY service_type.service_type_id;

CREATE TABLE service_request (
    request_id        BIGINT      NOT NULL DEFAULT nextval('seq_request_id'),
    client_id         BIGINT      NOT NULL,
    elderly_id        BIGINT      NOT NULL,
    requested_start   TIMESTAMPTZ NOT NULL,
    requested_end     TIMESTAMPTZ NOT NULL,
    transfer_required BOOLEAN     NOT NULL,
    request_status    VARCHAR(10) NOT NULL,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    expected_payout   NUMERIC(10,2),
    CONSTRAINT pk_service_request PRIMARY KEY (request_id),
    CONSTRAINT fk_sr_client  FOREIGN KEY (client_id)  REFERENCES client (person_id),
    CONSTRAINT fk_sr_elderly FOREIGN KEY (elderly_id) REFERENCES elderly_person (person_id),
    CONSTRAINT ck_sr_status CHECK (request_status IN ('open','assigned','completed','cancelled')),
    CONSTRAINT ck_sr_window CHECK (requested_end > requested_start),
    CONSTRAINT ck_sr_payout CHECK (expected_payout IS NULL OR expected_payout >= 0)
);
ALTER SEQUENCE seq_request_id OWNED BY service_request.request_id;

CREATE TABLE request_service (
    request_id      BIGINT NOT NULL,
    service_type_id BIGINT NOT NULL,
    CONSTRAINT pk_request_service PRIMARY KEY (request_id, service_type_id),
    CONSTRAINT fk_rs_request FOREIGN KEY (request_id)      REFERENCES service_request (request_id),
    CONSTRAINT fk_rs_service FOREIGN KEY (service_type_id) REFERENCES service_type (service_type_id)
);

CREATE TABLE request_qualification (
    request_id        BIGINT      NOT NULL,
    qualification_id  BIGINT      NOT NULL,
    requirement_level VARCHAR(10) NOT NULL,
    CONSTRAINT pk_request_qualification PRIMARY KEY (request_id, qualification_id),
    CONSTRAINT fk_rq_request FOREIGN KEY (request_id)       REFERENCES service_request (request_id),
    CONSTRAINT fk_rq_qual    FOREIGN KEY (qualification_id) REFERENCES qualification (qualification_id),
    CONSTRAINT ck_rq_level CHECK (requirement_level IN ('mandatory','preferred'))
);

CREATE TABLE application (
    application_id     BIGINT      NOT NULL DEFAULT nextval('seq_application_id'),
    request_id         BIGINT      NOT NULL,
    caregiver_id       BIGINT      NOT NULL,
    application_status VARCHAR(10) NOT NULL,
    applied_at         TIMESTAMPTZ NOT NULL,
    decided_at         TIMESTAMPTZ,
    CONSTRAINT pk_application PRIMARY KEY (application_id),
    CONSTRAINT fk_app_request   FOREIGN KEY (request_id)   REFERENCES service_request (request_id),
    CONSTRAINT fk_app_caregiver FOREIGN KEY (caregiver_id) REFERENCES caregiver (person_id),
    CONSTRAINT ck_app_status CHECK (application_status IN ('pending','accepted','rejected','withdrawn','ended')),
    CONSTRAINT ak_app_request_caregiver UNIQUE (request_id, caregiver_id)
);
ALTER SEQUENCE seq_application_id OWNED BY application.application_id;

-- NOTE (me): IMPORTANT one. Many caregivers can apply, but only ONE can be 'accepted'
-- at a time for a request. This partial index enforces that. To swap caregiver: set the old
-- application to 'ended' first, then accept the new one (old visits stay for history).
-- At most one accepted application per request
CREATE UNIQUE INDEX uq_one_accepted_per_request
    ON application (request_id)
    WHERE application_status = 'accepted';

-- NOTE (me): the actual job happening. An accepted application -> one or more visits (one request
-- can have many visits, e.g. recurring care; each visit has its own status).
-- visit_status goes scheduled -> in_progress -> awaiting_summary -> completed (Member 4's
-- transactions move it, NOT me). location CHECK: can't clock in unless location_verified.
-- The summary fields (care_provided..summary_submitted_at) are merged INTO visit (was a separate
-- 1:1 VISIT_SUMMARY table; folded in to simplify - they're null until the summary is submitted).
-- At most one rating per visit.
CREATE TABLE visit (
    visit_id             BIGINT      NOT NULL DEFAULT nextval('seq_visit_id'),
    application_id       BIGINT      NOT NULL,
    scheduled_start      TIMESTAMPTZ NOT NULL,
    scheduled_end        TIMESTAMPTZ NOT NULL,
    clock_in_at          TIMESTAMPTZ,
    clock_out_at         TIMESTAMPTZ,
    location_verified    BOOLEAN,
    visit_status         VARCHAR(16) NOT NULL,
    client_charge        NUMERIC(10,2),
    caregiver_payout     NUMERIC(10,2),
    care_provided        TEXT,          -- summary fields (null until the summary is submitted)
    observations         TEXT,
    follow_up_concerns   TEXT,
    summary_submitted_at TIMESTAMPTZ,
    CONSTRAINT pk_visit PRIMARY KEY (visit_id),
    CONSTRAINT fk_visit_application FOREIGN KEY (application_id) REFERENCES application (application_id),
    CONSTRAINT ck_visit_status CHECK (visit_status IN ('scheduled','in_progress','awaiting_summary','completed','cancelled')),
    CONSTRAINT ck_visit_sched_window CHECK (scheduled_end > scheduled_start),
    CONSTRAINT ck_visit_clock_order CHECK (clock_out_at IS NULL OR clock_in_at IS NULL OR clock_out_at > clock_in_at),
    CONSTRAINT ck_visit_location CHECK (clock_in_at IS NULL OR location_verified IS TRUE),
    CONSTRAINT ck_visit_charge CHECK (client_charge IS NULL OR client_charge >= 0),
    CONSTRAINT ck_visit_payout CHECK (caregiver_payout IS NULL OR caregiver_payout >= 0)
);
ALTER SEQUENCE seq_visit_id OWNED BY visit.visit_id;

CREATE TABLE rating (
    rating_id    BIGINT      NOT NULL DEFAULT nextval('seq_rating_id'),
    visit_id     BIGINT      NOT NULL,
    client_id    BIGINT      NOT NULL,
    rating_value SMALLINT    NOT NULL,
    comments     TEXT,
    rated_at     TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_rating PRIMARY KEY (rating_id),
    CONSTRAINT fk_rating_visit  FOREIGN KEY (visit_id)  REFERENCES visit (visit_id),
    CONSTRAINT fk_rating_client FOREIGN KEY (client_id) REFERENCES client (person_id),
    CONSTRAINT ak_rating_visit UNIQUE (visit_id),
    CONSTRAINT ck_rating_value CHECK (rating_value BETWEEN 1 AND 5)
);
ALTER SEQUENCE seq_rating_id OWNED BY rating.rating_id;

-- Medical conditions and the care recipients who have them
CREATE TABLE medical_condition (
    condition_id   BIGINT       NOT NULL DEFAULT nextval('seq_condition_id'),
    condition_name VARCHAR(150) NOT NULL,
    CONSTRAINT pk_medical_condition PRIMARY KEY (condition_id),
    CONSTRAINT ak_condition_name UNIQUE (condition_name)
);
ALTER SEQUENCE seq_condition_id OWNED BY medical_condition.condition_id;

CREATE TABLE elderly_condition (
    elderly_id   BIGINT NOT NULL,
    condition_id BIGINT NOT NULL,
    notes        TEXT,
    CONSTRAINT pk_elderly_condition PRIMARY KEY (elderly_id, condition_id),
    CONSTRAINT fk_ec_elderly   FOREIGN KEY (elderly_id)   REFERENCES elderly_person (person_id),
    CONSTRAINT fk_ec_condition FOREIGN KEY (condition_id) REFERENCES medical_condition (condition_id)
);

-- NOTE (me): indexes = speed-up for lookups. Postgres doesn't auto-index FK columns, so I
-- index the ones used in joins + the columns queries filter on (status, schedule). Defence
-- line: "indexes chosen for the joins and filters the queries actually run."
-- Indexes on foreign-key columns for joins
CREATE INDEX idx_cauth_client         ON client_authorization (client_id);
CREATE INDEX idx_cauth_elderly        ON client_authorization (elderly_id);
CREATE INDEX idx_enrol_caregiver      ON training_enrolment (caregiver_id);
CREATE INDEX idx_enrol_programme      ON training_enrolment (programme_id);
CREATE INDEX idx_assess_enrol         ON assessment (enrolment_id);
CREATE INDEX idx_cq_caregiver         ON caregiver_qualification (caregiver_id);
CREATE INDEX idx_cq_qualification     ON caregiver_qualification (qualification_id);
CREATE INDEX idx_avail_caregiver      ON caregiver_availability (caregiver_id);
CREATE INDEX idx_sr_client            ON service_request (client_id);
CREATE INDEX idx_sr_elderly           ON service_request (elderly_id);
CREATE INDEX idx_app_request          ON application (request_id);
CREATE INDEX idx_visit_application    ON visit (application_id);
CREATE INDEX idx_rating_client        ON rating (client_id);
CREATE INDEX idx_ec_condition         ON elderly_condition (condition_id);

-- Indexes on columns used by operational filters and ordering
CREATE INDEX idx_sr_status            ON service_request (request_status);
CREATE INDEX idx_visit_sched_start    ON visit (scheduled_start);
CREATE INDEX idx_visit_status         ON visit (visit_status);
CREATE INDEX idx_app_caregiver_status ON application (caregiver_id, application_status);

-- NOTE (me): views = saved queries / pre-made windows into the data. No data stored, they
-- read live from tables. The PDPA bit lives here: v_job_board hides name+address (shows only
-- initials + first 2 postal digits) BEFORE acceptance. v_accepted_assignment_detail shows the
-- full info, only to the accepted caregiver. v_visit_duration computes duration (not stored).
-- Job board: PDPA-masked open requests (client initials and postal sector only)
CREATE VIEW v_job_board AS
SELECT
    sr.request_id,
    left(pc.first_name, 1) || left(pc.last_name, 1) AS client_initials,
    left(ep.postal_code, 2)                         AS postal_sector,
    ep.mobility_level,
    sr.transfer_required,
    sr.requested_start,
    sr.requested_end,
    sr.expected_payout,
    sr.created_at
FROM service_request sr
JOIN client         c  ON c.person_id  = sr.client_id
JOIN person         pc ON pc.person_id = c.person_id
JOIN elderly_person ep ON ep.person_id = sr.elderly_id
WHERE sr.request_status = 'open';

-- Required qualifications for each open request
CREATE VIEW v_job_board_qualifications AS
SELECT
    rq.request_id,
    q.qualification_name,
    rq.requirement_level
FROM request_qualification rq
JOIN qualification   q  ON q.qualification_id = rq.qualification_id
JOIN service_request sr ON sr.request_id = rq.request_id
WHERE sr.request_status = 'open';

-- Full request detail, visible only to the accepted caregiver
CREATE VIEW v_accepted_assignment_detail AS
SELECT
    a.application_id,
    a.caregiver_id,
    sr.request_id,
    pc.first_name || ' ' || pc.last_name AS client_name,
    pe.first_name || ' ' || pe.last_name AS elderly_name,
    ep.home_address,
    ep.postal_code,
    ep.mobility_level,
    sr.requested_start,
    sr.requested_end,
    sr.transfer_required,
    sr.expected_payout
FROM application a
JOIN service_request sr ON sr.request_id = a.request_id
JOIN client         c  ON c.person_id  = sr.client_id
JOIN person         pc ON pc.person_id = c.person_id
JOIN elderly_person ep ON ep.person_id = sr.elderly_id
JOIN person         pe ON pe.person_id = ep.person_id
WHERE a.application_status = 'accepted';

-- Completed visits with their summaries (summary fields now live on visit itself)
CREATE VIEW v_visit_history AS
SELECT
    v.visit_id,
    a.caregiver_id,
    sr.request_id,
    sr.elderly_id,
    v.scheduled_start,
    v.clock_in_at,
    v.clock_out_at,
    v.visit_status,
    v.care_provided,
    v.observations,
    v.follow_up_concerns,
    v.summary_submitted_at
FROM visit v
JOIN application     a  ON a.application_id = v.application_id
JOIN service_request sr ON sr.request_id = a.request_id
WHERE v.visit_status = 'completed';

-- Visit duration derived from clock times (not stored)
CREATE VIEW v_visit_duration AS
SELECT
    v.visit_id,
    a.caregiver_id,
    v.clock_in_at,
    v.clock_out_at,
    EXTRACT(EPOCH FROM (v.clock_out_at - v.clock_in_at)) / 3600.0 AS duration_hours,
    v.client_charge,
    v.caregiver_payout
FROM visit v
JOIN application a ON a.application_id = v.application_id
WHERE v.clock_in_at IS NOT NULL AND v.clock_out_at IS NOT NULL;

-- NOTE (me): triggers = auto-checks that run BEFORE insert/update and BLOCK bad data.
-- I have exactly 3, and they only VALIDATE (reject) - they never change a status (that's
-- Member 4's job). Simple one-row rules are CHECKs instead; triggers are only for rules
-- that need to look at OTHER tables. The 3:
--   1. can't apply unless caregiver is active + has the required mandatory certs
--   2. can't raise a request without valid authorization
--   3. can't rate unless the visit is completed and it's your own visit
-- Reject an application unless the caregiver is active and holds every
-- mandatory qualification the request requires (verified and unexpired)
CREATE OR REPLACE FUNCTION trg_check_application_eligibility()
RETURNS TRIGGER AS $$
DECLARE
    v_status           caregiver.caregiver_status%TYPE;
    v_missing_mandatory INTEGER;
BEGIN
    SELECT caregiver_status INTO v_status
    FROM caregiver WHERE person_id = NEW.caregiver_id;

    IF v_status IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'Caregiver % is not active (status=%); cannot apply',
            NEW.caregiver_id, v_status;
    END IF;

    SELECT count(*) INTO v_missing_mandatory
    FROM request_qualification rq
    WHERE rq.request_id = NEW.request_id
      AND rq.requirement_level = 'mandatory'
      AND NOT EXISTS (
          SELECT 1
          FROM caregiver_qualification cq
          WHERE cq.caregiver_id = NEW.caregiver_id
            AND cq.qualification_id = rq.qualification_id
            AND cq.verification_status = 'verified'
            AND (cq.expires_on IS NULL OR cq.expires_on >= CURRENT_DATE)
      );

    IF v_missing_mandatory > 0 THEN
        RAISE EXCEPTION 'Caregiver % is missing % mandatory qualification(s) for request %',
            NEW.caregiver_id, v_missing_mandatory, NEW.request_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER check_application_eligibility
    BEFORE INSERT OR UPDATE OF caregiver_id, request_id, application_status
    ON application
    FOR EACH ROW
    WHEN (NEW.application_status IN ('pending','accepted'))
    EXECUTE FUNCTION trg_check_application_eligibility();

-- Reject a service request unless the client holds an active authorization
-- with can_submit_request over that care recipient
CREATE OR REPLACE FUNCTION trg_check_request_authorization()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM client_authorization ca
        WHERE ca.client_id  = NEW.client_id
          AND ca.elderly_id = NEW.elderly_id
          AND ca.status = 'active'
          AND ca.can_submit_request IS TRUE
          AND ca.valid_from <= now()
          AND (ca.valid_until IS NULL OR ca.valid_until >= now())
    ) THEN
        RAISE EXCEPTION 'Client % has no active authorization with can_submit_request over elderly %',
            NEW.client_id, NEW.elderly_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER check_request_authorization
    BEFORE INSERT OR UPDATE OF client_id, elderly_id
    ON service_request
    FOR EACH ROW
    EXECUTE FUNCTION trg_check_request_authorization();

-- Reject a rating unless its visit is completed and the rating client owns the request
CREATE OR REPLACE FUNCTION trg_check_rating_ownership()
RETURNS TRIGGER AS $$
DECLARE
    v_visit_status visit.visit_status%TYPE;
    v_owner_client BIGINT;
BEGIN
    SELECT v.visit_status, sr.client_id
    INTO v_visit_status, v_owner_client
    FROM visit v
    JOIN application     a  ON a.application_id = v.application_id
    JOIN service_request sr ON sr.request_id    = a.request_id
    WHERE v.visit_id = NEW.visit_id;

    IF v_visit_status IS DISTINCT FROM 'completed' THEN
        RAISE EXCEPTION 'Cannot rate visit %: status is % (must be completed)',
            NEW.visit_id, v_visit_status;
    END IF;

    IF NEW.client_id IS DISTINCT FROM v_owner_client THEN
        RAISE EXCEPTION 'Client % does not own visit % (owner is %)',
            NEW.client_id, NEW.visit_id, v_owner_client;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER check_rating_ownership
    BEFORE INSERT OR UPDATE OF visit_id, client_id
    ON rating
    FOR EACH ROW
    EXECUTE FUNCTION trg_check_rating_ownership();
