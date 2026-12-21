# Care2U — Handoff from Member 3 (Physical DB) to Members 4 & 5

Read this before you run anything or write transactions/queries.

- **Member 4 (Task 4 + 6):** business rules, data governance, transaction scripts — run on top of my schema + seed.
- **Member 5 (Task 7):** business SQL queries — read my schema + seed.

---

## 1. How to run

1. Create a database first, e.g. in pgAdmin (right-click Databases → Create → Database) or
   `CREATE DATABASE care2u;`. Then open a Query Tool on it.
2. Run these two files into it, in this order, on PostgreSQL 14 or newer:

```
01_schema.sql       -- structure: schema, tables, sequences, constraints, indexes, views, triggers
02_seed_data.sql    -- sample data
```

Then build your own scripts on top. (`03_verify_counts.sql` and `04_negative_tests.sql` are optional
checks I used for the report — you don't need them, but they're there if useful.)

- Everything lives in a schema called **`care2u`**. Put `SET search_path = care2u;` at the top of your
  scripts, or schema-qualify your table names.
- Always run `01_schema.sql` right before `02_seed_data.sql` (see Conditions, §5).
- Exact column names and types for every table are in the data dictionary in my report file
  (`REPORT_Task5_PhysicalDesign.md`) — use that as your column reference.

---

## 2. What I built (`01_schema.sql`)

- **21 tables**, created parent-to-child so foreign keys resolve. (VISIT_SUMMARY was merged into VISIT:
  the summary fields — `care_provided`, `observations`, `follow_up_concerns`, `summary_submitted_at` —
  are now nullable columns ON the `visit` row, filled when the summary is submitted.)
- **Keys:** `PERSON` holds the generated id; `CLIENT` / `ELDERLY_PERSON` / `CAREGIVER` reuse it as
  PK = FK (one person can hold more than one role).
- **14 sequences**, one per surrogate key, supplied via `DEFAULT nextval(...)`.
- **Constraints:** primary/foreign keys, CHECKs on all status/code values and on amounts, dates and
  time-ordering, plus unique keys (including one rating per visit).
- **A1 rule:** a partial unique index allows only one accepted application per request.
- **5 views:**
  - `v_job_board` — open requests, PDPA-masked (client initials + postal sector only).
  - `v_job_board_qualifications` — required qualifications per open request.
  - `v_accepted_assignment_detail` — full client/elderly detail, accepted caregiver only.
  - `v_visit_history` — completed visits with their summaries.
  - `v_visit_duration` — visit duration derived from clock times (not stored).
- **3 validation-only triggers** (see §3).

**Use the views instead of rebuilding their joins.** For the PDPA-masked job board query `v_job_board`
(do not re-derive the masking yourself); for the accepted caregiver's full detail use
`v_accepted_assignment_detail`; for visit duration use `v_visit_duration`.

---

## 3. Validation triggers (what will reject your inserts)

Three triggers, all cross-table. They only **reject** bad data — they never change a status.

1. **Application eligibility** — a caregiver can apply only if `caregiver_status = 'active'` and holds
   a verified, unexpired copy of every mandatory qualification the request requires.
2. **Request authorization** — a request requires the client to hold an active `client_authorization`
   with `can_submit_request = true` over that elderly person.
3. **Rating ownership** — a rating is allowed only on a `completed` visit, and only by the client who
   owns that visit's request (one rating per visit).

Single-row rules (rating 1–5, clock-out after clock-in, clock-in only if `location_verified`) are
plain CHECK constraints, not triggers.

---

## 4. Contracts you must follow

**Status transitions are yours (Member 4).** My triggers validate only; they never set a status. All
state changes happen in your transactions. The visit lifecycle is:

```
scheduled --clock in--> in_progress --clock out--> awaiting_summary --summary submitted--> completed
            (cancelled from any state before completed)
```

`in_progress` is a real value — don't skip it. The schema does not force "summary before completed",
so your scripts must do the steps in order.

**Submitting a visit summary is now an UPDATE, not an INSERT (changed).** VISIT_SUMMARY was merged
into VISIT, so there is no VISIT_SUMMARY table. Your "submit summary" transaction sets the summary
columns on the visit row:

```sql
UPDATE visit
   SET care_provided = :care, observations = :obs, follow_up_concerns = :concerns,
       summary_submitted_at = now(), visit_status = 'completed'
 WHERE visit_id = :v;
```

A visit "has a summary" when `care_provided IS NOT NULL`.

**Booking model:** one request → one OR many visits. Each visit has its own status, so a single visit
can be `cancelled` without touching its siblings (just set that one visit's `visit_status`).

**Replacing a caregiver (A1).** Only one application per request may be `accepted`. To swap caregiver:
set the old application to `ended` first (this frees the rule), then accept the new one. The old
application and its visits stay for history. (`application_status`: pending, accepted, rejected,
withdrawn, ended.) In order, inside one transaction:

```sql
UPDATE application SET application_status = 'ended'
 WHERE request_id = :r AND application_status = 'accepted';
INSERT INTO application (request_id, caregiver_id, application_status, applied_at, decided_at)
VALUES (:r, :new_caregiver, 'accepted', now(), now());
```

**Don't insert explicit ids.** Let `DEFAULT nextval(...)` fill surrogate keys. After the seed, all
sequences are advanced past the loaded data, so your inserts won't collide.

**Don't modify the schema yourselves.** If you need a structural change, send it to me — I update
`01_schema.sql` and you re-run `01` then `02`.

---

## 5. Conditions to be aware of

- **Run order / re-seeding.** `01_schema.sql` starts with `DROP SCHEMA IF EXISTS care2u CASCADE`, so
  re-running it wipes and rebuilds everything. The seed uses fixed id math (client = 20+g,
  elderly = 40+g) that only works when ids start at 1, i.e. on a fresh schema. So to reload data,
  always run `01` then `02`, in that order. Running `02` twice without `01` fails on a duplicate key
  (it rolls back cleanly — no half-loaded data).

- **"Trained" caregiver invariant.** The eligibility trigger treats `caregiver_status = 'active'` as
  "trained". The seed guarantees every active caregiver has passed the mandatory assessment. If your
  transactions create or activate caregivers, keep this true (an active caregiver must have a passed
  mandatory assessment), or the eligibility checks stop being meaningful.

- **`expected_payout` is PER VISIT, not per request** (on `service_request`). It lines up with
  `visit.caregiver_payout` (also per visit) for a clean estimate-vs-actual comparison. **Member 5:**
  for a whole-request estimate, multiply by the number of visits on that request.

- **`postal_code`** (on `elderly_person`) — `v_job_board` exposes only the first 2 digits (postal
  sector) before acceptance; the full address is in `v_accepted_assignment_detail`.

---

## 6. Where your tasks map

Every task has a home in the schema, so you shouldn't need a structural change:
- **Member 4 (Task 6):** request → `service_request` + `request_service` + `request_qualification`;
  apply → `application`; accept → partial unique index; clock in/out → `visit`; summary →
  `visit` summary columns (UPDATE, see §4); rating → `rating`.
- **Member 5 (Task 7):** upcoming visits → `visit.scheduled_start`; available caregivers →
  `caregiver_availability`; request tracking → `request_status`; top-rated → `rating`; monthly
  revenue → `client_charge` + visit dates; most-requested services → `request_service`; average
  duration → `v_visit_duration`.

---

## 7. Data you can rely on (`02_seed_data.sql`)

Booking model (FINAL): **one request → one OR MANY visits** (recurring care is the real-world norm).
Each visit has its own status, so a single visit can be cancelled without affecting its siblings.
Scoped out: recurrence-rule storage and cancellation side-effects (refunds/rebooking).
Note: `VISIT_SUMMARY` has been merged into `VISIT` (summary fields are now nullable columns on VISIT),
reducing the schema from 22 to 21 tables.

- 20 caregivers (16 active, 1 pending, 1 suspended, 2 inactive), 20 clients, 30 elderly.
- **50 service requests**: 40 assigned, 6 open, 4 cancelled, dated across 2026. Assigned requests have
  one or more visits (recurring mix).
- **118 visits** (1–4 per accepted/ended application): ~101 completed, ~5 cancelled, ~4 awaiting_summary,
  ~8 scheduled. Includes a replaced-caregiver case (request 1), which is also the **cancel-sibling
  demo**: visit 2 is `cancelled` while visits 1 and 3 are `completed`.
- Completed visits carry their summary (on the visit row); ~80% of completed visits are rated.
- 12 preferred-caregiver designations.
- Elderly person 41 has two authorised clients (A2). Caregivers with failed / pending / retaken
  assessments (A3). Reference data: 4 service types, 4 qualifications, 4 programmes, 6 conditions.

---

## Questions / schema changes
Message me (Member 3) on the group chat. For a structural change, describe what you need — I'll update
`01_schema.sql` and let you know to re-run `01` then `02`.
