# Care2U — Task 5: Physical Design & PostgreSQL Implementation
**Report contribution by Member 3**

*For the consolidated group report, this contribution supplies three numbered sections:*
- *Section 8 — Data Dictionary (the physical dictionary near the end of this file)*
- *Section 10 — Physical Design*
- *Section 11 — PostgreSQL Implementation*
*plus the Member 3 portion of the AI Usage Declaration appendix. Member 6 to merge into place.*

---

## Section 10 — Physical Design

### 10.1 Overview
The logical model from Task 3 was implemented in PostgreSQL 18 as a single dedicated schema, `care2u`,
as **21 tables**. (The logical model listed 22 relations; during physical design we merged the 1:1
`VISIT_SUMMARY` into `VISIT`, since the summary is a strict one-to-one extension of a visit — see
§10.3.) The implementation script (`01_schema.sql`) is re-runnable: it begins with
`DROP SCHEMA IF EXISTS care2u CASCADE` and rebuilds all objects, so the physical database can always
be regenerated from scratch.

**Booking model:** one service request has one or more visits (recurring care is the real-world norm);
each visit carries its own status, so a single visit can be cancelled without affecting its siblings.

The physical design preserves the normalised (3NF) logical model from Task 3: no derived values are
stored (age and visit duration are computed in views, not columns), and descriptive data is kept in
its own relation and referenced by key, so the normalisation achieved in Task 3 is not weakened by
the physical implementation.

### 10.2 Data type choices
Logical domains from the Task 3 data dictionary were mapped to PostgreSQL types as follows:

| Logical domain | PostgreSQL type | Reason |
|---|---|---|
| Identifier (surrogate key) | `BIGINT` via explicit sequence | Scales without exhausting; uniform across all tables |
| Short/bounded text | `VARCHAR(n)` | Length cap documents intent and catches bad input |
| Free text (address, notes, comments) | `TEXT` | No arbitrary truncation of narrative fields |
| Money, SGD (payout, charge) | `NUMERIC(10,2)` | Exact decimal; floating point is never used for money |
| Height / weight | `NUMERIC(5,2)` | Exact and suitably bounded |
| Date of birth | `DATE` | No time component; age is derived in a view, not stored |
| Timestamps (clock-in/out, applied_at, …) | `TIMESTAMPTZ` | Timezone-aware for real clock events |
| Flags (transfer_required, location_verified, …) | `BOOLEAN` | True/false domain |
| Coded status fields | `VARCHAR` + `CHECK` | Allowed values enforced against the data dictionary |

### 10.3 Key strategy — supertype/subtype
`PERSON` holds the generated `person_id`. `CLIENT`, `ELDERLY_PERSON`, and `CAREGIVER` each reuse
`person_id` as **both primary key and foreign key** to `PERSON`. This lets one natural person hold
multiple roles (e.g. a client who is also a care recipient) without duplicating personal data,
directly supporting assumption A5. Associative tables (`REQUEST_SERVICE`, `REQUEST_QUALIFICATION`,
`PREFERRED_CAREGIVER`, `ELDERLY_CONDITION`) use composite primary keys of their two foreign keys.

The visit summary (care_provided, observations, follow_up_concerns, submitted time) is held as
nullable columns on `VISIT` rather than a separate table, because it is a strict 1:1 extension of a
visit. This merge reduces the schema from 22 to 21 tables while remaining in 3NF.

### 10.4 Sequences
Every surrogate key is backed by an **explicit `CREATE SEQUENCE`** object (14 in total), each tied to
its column with `OWNED BY` and supplied via `DEFAULT nextval(...)`. Explicit sequences were chosen
over `GENERATED AS IDENTITY` so the sequence objects are visible and uniform (one mechanism to
defend), and `OWNED BY` ensures they are dropped together with the schema on a rebuild.

### 10.5 Constraints
- **Primary keys:** one per table (21).
- **Foreign keys:** enforcing every relationship in the Task 3 schema (the VISIT_SUMMARY→VISIT foreign
  key is removed after the merge).
- **CHECK constraints:** allowed values for every status/code column (transcribed from the Task 3
  data dictionary §3.2); `rating_value BETWEEN 1 AND 5`; positive height/weight; and time-ordering
  rules (`requested_end > requested_start`, `scheduled_end > scheduled_start`,
  `available_until > available_from`, `clock_out_at > clock_in_at`). Time-ordering checks are
  NULL-tolerant so an open visit with no clock times is still valid.
- **Nullable unique attribute:** `PERSON.email` is `UNIQUE` but nullable (documented as a nullable
  unique attribute, not an alternate key, since a true candidate key cannot be null).
- **Single-row rule as a CHECK:** `clock_in_at IS NULL OR location_verified IS TRUE` — a caregiver
  cannot clock in unless location verification succeeded. Implemented as a CHECK (not a trigger)
  because it involves only one row.

### 10.6 Enforcing "one accepted application per request" (A1)
A **partial unique index** enforces that a request has at most one accepted application:
`CREATE UNIQUE INDEX uq_one_accepted_per_request ON application (request_id) WHERE application_status
= 'accepted'`. Replacing a caregiver is done by first setting the old application to `ended` (freeing
the index), then accepting the new one; the old application and its visits are retained for history.

### 10.7 Indexes and rationale
Foreign-key columns are not auto-indexed in PostgreSQL, so 14 FK columns used in joins are indexed.
Four further indexes support the operational queries the brief requires:

| Index | Supports |
|---|---|
| `idx_sr_status` (service_request.request_status) | Job-board / open-request scans |
| `idx_visit_sched_start` (visit.scheduled_start) | Upcoming-visit listings |
| `idx_visit_status` (visit.visit_status) | Status dashboards |
| `idx_app_caregiver_status` (application.caregiver_id, application_status) | A caregiver's active applications |

### 10.8 Views
Five views were created. Two implement the PDPA requirement by **masking** data:

| View | Purpose |
|---|---|
| `v_job_board` | Open requests shown pre-acceptance: **client initials + postal sector only** (no full name/address) |
| `v_job_board_qualifications` | Required qualifications per open request |
| `v_accepted_assignment_detail` | Full client/elderly details, visible only for the **accepted** caregiver |
| `v_visit_history` | Completed visits with their summaries |
| `v_visit_duration` | Visit duration derived from clock times (not stored, per 3NF) |

### 10.9 Triggers and functions (validation only)
Three triggers enforce cross-table business rules by **rejecting** invalid data (they never change a
status — status transitions are handled by Member 4's transaction scripts). Each trigger is backed by
a PL/pgSQL **function**, so the "functions" encouraged object is satisfied by these three functions.
Stored procedures were considered but not used: no routine in this design needs its own transaction
control, so trigger-backed functions were the simpler and more defensible choice.

1. **Application eligibility** — a caregiver may apply only if active and holding every verified,
   unexpired mandatory qualification the request requires.
2. **Request authorization** — a service request requires the client to hold an active authorization
   with `can_submit_request` over that care recipient (A2).
3. **Rating ownership** — a rating is allowed only on a completed visit, by the client who owns that
   visit's request (A7).

**Object checklist (Task 5):** tables, constraints, sequences, indexes, views — all present
(required); triggers and functions — present (encouraged); stored procedures — deliberately not used.

---

## Section 11 — PostgreSQL Implementation

### 11.1 Deliverables
- `01_schema.sql` — DDL: schema, 14 sequences, 21 tables, constraints, indexes, 5 views, 3 triggers.
- `02_seed_data.sql` — sample data, one transaction, with sequence resets at the end.

### 11.2 Sample data loaded
Generated programmatically (`generate_series`) to guarantee counts and spread dates across 2026 so
analytical queries have signal. All counts meet or exceed the brief's minimums.

**[PLACEHOLDER: paste Screenshot 1 — row counts for all 21 tables]**

Key counts: 20 caregivers, 20 clients, 30 elderly persons, 50 service requests, **118 visits**,
~81 ratings, 12 preferred-caregiver designations. A request has one or more visits (recurring),
so visits exceed requests; only *assigned* requests produce visits (open and cancelled ones do not).

**[PLACEHOLDER: paste Screenshot 2 — a request with multiple visits (one-to-many) and the
request-1 example where one visit is cancelled while its siblings proceed]**

Deliberately included edge cases (to exercise the business rules and support analytics):
- Caregiver statuses: active / pending / suspended / inactive.
- A failed assessment, a pending one, and a retake (fail then pass).
- A care recipient (elderly 41) with two authorised clients (A2).
- A replaced-caregiver case (request 1): original application `ended`, new caregiver accepted, old
  visits retained (A1).
- A **recurring booking with one visit cancelled while its siblings continue** (request 1), showing
  per-visit independent status.
- A visit-status mix (completed / awaiting_summary / scheduled / cancelled) and ~20% of completed
  visits left unrated (ratings optional, A7).

### 11.3 Constraint and rule verification (negative tests)
Each test attempted an invalid operation and the database correctly rejected it. This demonstrates
all three enforcement mechanisms — CHECK constraints, triggers, and the partial unique index.

| # | Attempted invalid action | Mechanism | Result |
|---|---|---|---|
| 1 | Insert a rating of 7 | CHECK `ck_rating_value` | Rejected |
| 2 | Visit with clock-out before clock-in | CHECK `ck_visit_clock_order` | Rejected |
| 3 | Inactive caregiver applies | Trigger (eligibility) | Rejected |
| 4 | Second accepted application on one request | Partial unique index | Rejected |
| 5 | Rate a scheduled (not completed) visit | Trigger (rating ownership) | Rejected |

**[PLACEHOLDER: paste Screenshot 3 — Test 1 error (ck_rating_value)]**

**[PLACEHOLDER: paste Screenshot 4 — Test 2 error (ck_visit_clock_order)]**

**[PLACEHOLDER: paste Screenshot 5 — Test 3 error (caregiver not active)]**

**[PLACEHOLDER: paste Screenshot 6 — Test 4 error (uq_one_accepted_per_request)]**

**[PLACEHOLDER: paste Screenshot 7 — Test 5 error (rating on non-completed visit)]**

---

## Section 8 — Data Dictionary (physical)
*(Goes into report Section 8. Extends the Task 3 logical dictionary; Member 2's logical descriptions
still apply.)*

Physical types, nullability, keys and constraints for every column.

> Legend: PK = primary key, FK = foreign key, AK = alternate key, UQ = unique, NN = not null.

### PERSON
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| person_id | BIGINT | NN | PK; default nextval(seq_person_id) |
| first_name | VARCHAR(100) | NN | |
| last_name | VARCHAR(100) | NN | |
| date_of_birth | DATE | NN | CHECK ≤ current date |
| phone | VARCHAR(20) | null | |
| email | VARCHAR(255) | null | UQ (nullable unique attribute) |

### CLIENT
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| person_id | BIGINT | NN | PK, FK → person |
| client_status | VARCHAR(10) | NN | CHECK in (active, inactive) |

### ELDERLY_PERSON
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| person_id | BIGINT | NN | PK, FK → person |
| height_cm | NUMERIC(5,2) | null | CHECK > 0 |
| weight_kg | NUMERIC(5,2) | null | CHECK > 0 |
| mobility_level | VARCHAR(15) | NN | CHECK in (independent, walking_aid, wheelchair, other) |
| home_address | TEXT | NN | |
| postal_code | VARCHAR(6) | null | [M3] source for partial-address view |

### CAREGIVER
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| person_id | BIGINT | NN | PK, FK → person |
| caregiver_status | VARCHAR(10) | NN | CHECK in (pending, active, suspended, inactive) |

### CLIENT_AUTHORIZATION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| authorization_id | BIGINT | NN | PK; default nextval |
| client_id | BIGINT | NN | FK → client |
| elderly_id | BIGINT | NN | FK → elderly_person |
| relationship | VARCHAR(50) | NN | |
| status | VARCHAR(10) | NN | CHECK in (pending, active, revoked, expired) |
| can_submit_request | BOOLEAN | NN | |
| can_view_records | BOOLEAN | NN | |
| valid_from | TIMESTAMPTZ | NN | |
| valid_until | TIMESTAMPTZ | null | CHECK > valid_from |

### PREFERRED_CAREGIVER
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| client_id | BIGINT | NN | PK, FK → client |
| caregiver_id | BIGINT | NN | PK, FK → caregiver |
| designated_at | TIMESTAMPTZ | NN | |

### TRAINING_PROGRAMME
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| programme_id | BIGINT | NN | PK; default nextval |
| programme_name | VARCHAR(150) | NN | AK (UQ) |
| is_mandatory | BOOLEAN | NN | |
| active_status | VARCHAR(10) | NN | CHECK in (active, inactive) |

### TRAINING_ENROLMENT
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| enrolment_id | BIGINT | NN | PK; default nextval |
| caregiver_id | BIGINT | NN | FK → caregiver |
| programme_id | BIGINT | NN | FK → training_programme |
| enrolled_at | TIMESTAMPTZ | NN | |
| enrolment_status | VARCHAR(10) | NN | CHECK in (enrolled, completed, withdrawn) |

### ASSESSMENT
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| assessment_id | BIGINT | NN | PK; default nextval |
| enrolment_id | BIGINT | NN | FK → training_enrolment |
| assessed_at | TIMESTAMPTZ | NN | |
| result | VARCHAR(10) | NN | CHECK in (pass, fail, pending) |
| score | NUMERIC(5,2) | null | CHECK 0–100 |

### QUALIFICATION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| qualification_id | BIGINT | NN | PK; default nextval |
| qualification_name | VARCHAR(150) | NN | AK (UQ) |
| description | TEXT | null | |

### CAREGIVER_QUALIFICATION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| caregiver_qualification_id | BIGINT | NN | PK; default nextval |
| caregiver_id | BIGINT | NN | FK → caregiver |
| qualification_id | BIGINT | NN | FK → qualification |
| obtained_on | DATE | NN | |
| expires_on | DATE | null | CHECK ≥ obtained_on |
| verification_status | VARCHAR(10) | NN | CHECK in (pending, verified, rejected, expired) |
| (caregiver_id, qualification_id) | | | UQ (one of each per caregiver) |

### CAREGIVER_AVAILABILITY
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| availability_id | BIGINT | NN | PK; default nextval |
| caregiver_id | BIGINT | NN | FK → caregiver |
| available_from | TIMESTAMPTZ | NN | |
| available_until | TIMESTAMPTZ | NN | CHECK > available_from |

### SERVICE_TYPE
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| service_type_id | BIGINT | NN | PK; default nextval |
| service_name | VARCHAR(100) | NN | AK (UQ) |
| description | TEXT | null | |

### SERVICE_REQUEST
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| request_id | BIGINT | NN | PK; default nextval |
| client_id | BIGINT | NN | FK → client |
| elderly_id | BIGINT | NN | FK → elderly_person |
| requested_start | TIMESTAMPTZ | NN | |
| requested_end | TIMESTAMPTZ | NN | CHECK > requested_start |
| transfer_required | BOOLEAN | NN | |
| request_status | VARCHAR(10) | NN | CHECK in (open, assigned, completed, cancelled) |
| created_at | TIMESTAMPTZ | NN | default now() |
| expected_payout | NUMERIC(10,2) | null | [M3] per-visit quote; CHECK ≥ 0 |

### REQUEST_SERVICE
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| request_id | BIGINT | NN | PK, FK → service_request |
| service_type_id | BIGINT | NN | PK, FK → service_type |

### REQUEST_QUALIFICATION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| request_id | BIGINT | NN | PK, FK → service_request |
| qualification_id | BIGINT | NN | PK, FK → qualification |
| requirement_level | VARCHAR(10) | NN | CHECK in (mandatory, preferred) |

### APPLICATION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| application_id | BIGINT | NN | PK; default nextval |
| request_id | BIGINT | NN | FK → service_request |
| caregiver_id | BIGINT | NN | FK → caregiver |
| application_status | VARCHAR(10) | NN | CHECK in (pending, accepted, rejected, withdrawn, ended) |
| applied_at | TIMESTAMPTZ | NN | |
| decided_at | TIMESTAMPTZ | null | |
| (request_id, caregiver_id) | | | UQ (one application per caregiver per request) |
| (request_id) WHERE accepted | | | partial UQ index (one accepted per request) |

### VISIT
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| visit_id | BIGINT | NN | PK; default nextval |
| application_id | BIGINT | NN | FK → application |
| scheduled_start | TIMESTAMPTZ | NN | |
| scheduled_end | TIMESTAMPTZ | NN | CHECK > scheduled_start |
| clock_in_at | TIMESTAMPTZ | null | |
| clock_out_at | TIMESTAMPTZ | null | CHECK > clock_in_at (NULL-tolerant) |
| location_verified | BOOLEAN | null | CHECK: clock_in only if TRUE |
| visit_status | VARCHAR(16) | NN | CHECK in (scheduled, in_progress, awaiting_summary, completed, cancelled) |
| client_charge | NUMERIC(10,2) | null | CHECK ≥ 0 |
| caregiver_payout | NUMERIC(10,2) | null | CHECK ≥ 0 |
| care_provided | TEXT | null | summary (set when submitted; VISIT_SUMMARY merged in) |
| observations | TEXT | null | summary |
| follow_up_concerns | TEXT | null | summary |
| summary_submitted_at | TIMESTAMPTZ | null | summary |

*(The former VISIT_SUMMARY table has been merged into VISIT as the four nullable summary columns
above, since it was a strict 1:1 extension of a visit.)*

### RATING
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| rating_id | BIGINT | NN | PK; default nextval |
| visit_id | BIGINT | NN | FK → visit; **AK (UQ)** one rating per visit |
| client_id | BIGINT | NN | FK → client |
| rating_value | SMALLINT | NN | CHECK 1–5 |
| comments | TEXT | null | |
| rated_at | TIMESTAMPTZ | NN | |

### MEDICAL_CONDITION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| condition_id | BIGINT | NN | PK; default nextval |
| condition_name | VARCHAR(150) | NN | AK (UQ) |

### ELDERLY_CONDITION
| Column | Type | Null | Key / constraint |
|---|---|---|---|
| elderly_id | BIGINT | NN | PK, FK → elderly_person |
| condition_id | BIGINT | NN | PK, FK → medical_condition |
| notes | TEXT | null | |

---

## AI Usage Declaration (Member 3 portion)
*(For the group AI Usage appendix. Fill the group's standard table; summary below.)*

- **Tool used:** AI assistant (for SQL authoring, review, and explanation).
- **Where used:** drafting `01_schema.sql` and `02_seed_data.sql`; reviewing the Task 5 plan against
  the brief and Member 2's schema; generating verification and negative-test queries.
- **How outputs were handled:** every design decision was reviewed and justified against the brief
  and the team's assumptions (see WORKLOG). Two AI-introduced bugs were caught and fixed during
  verification (a caregiver/request duplicate in the seed; a wrong column name `c.caregiver_id`),
  and the application-eligibility rule was corrected from "any one" to "all" mandatory qualifications.
- **Accepted / modified / rejected examples:** accepted — partial unique index for A1, validation-only
  trigger design; modified — email reclassified from AK to nullable unique (per Member 2); rejected —
  mixing identity columns with explicit sequences (chose explicit sequences only).
- **Scope decisions (team + professor feedback):** merged the 1:1 VISIT_SUMMARY into VISIT to reduce
  the schema from 22 to 21 tables (a deliberate, justified simplification, not a blind cut); and
  settled the booking model as one request → one or many visits with each visit independently
  cancellable, scoping out recurrence-rule storage and cancellation side-effects as future work.
