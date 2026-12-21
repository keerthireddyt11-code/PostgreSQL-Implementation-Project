# PostgreSQL-Implementation-Project

**Enterprise Relational Database Design with AI-Assisted Engineering**

---

## About

This project designs and implements an enterprise-ready relational database for **Care2U**, a digital
platform that connects elderly clients and their families with freelance caregivers for Activities of
Daily Living (ADLs). The platform covers caregiver training and qualification, service requests,
caregiver applications and matching, visit management (clock-in/out with location verification), visit
summaries, ratings, and privacy-aware access to client information.

The goal is not just to build a database that works, but to reason about the design from first
principles: analysing the business critically, justifying each modelling decision, enforcing business
rules and data integrity at the database layer, and keeping the design flexible enough for future
growth (new service types, partner organisations, geographic expansion).

Built on **PostgreSQL**.

---

## Database lifecycle

The project works through the full database design lifecycle:

1. **Requirements analysis** — identify the problem, stakeholders, the information that must (and must
   not) be captured, the business events in the system, and assumptions where the brief is incomplete.
2. **Conceptual design** — an entity-relationship model of the organisation's data, independent of any
   database product.
3. **Logical design** — transform the conceptual model into a normalised relational schema (to 3NF):
   relations, primary/foreign/alternate keys, associative entities, and domain definitions.
4. **Physical design** — map the logical model to concrete PostgreSQL structures: data types, keys,
   sequences, indexes, views, and constraints, with each choice justified.
5. **Implementation** — DDL scripts creating the schema plus sample data, with integrity enforced by
   constraints and triggers.
6. **Transaction processing** — workflows that carry out core operations (submit request, apply,
   accept, clock in/out, submit summary, rate) while preserving data integrity.
7. **Business analytics** — operational, managerial, and analytical SQL queries for decision support.
8. **Scalability & AI readiness** — evaluation of future growth, role-based access and data masking,
   and how the data supports predictive assignment, demand forecasting, and recommendations.

---

## Key design features

- **One request, one or more visits** — a care request can be a single visit or a recurring set
  (e.g. several sessions over a week); each visit carries its own status, so a single visit can be
  cancelled without affecting the others.
- **Supertype/subtype people model** — a single person record can act as client, care recipient, or
  caregiver without duplicating personal data.
- **Integrity at the database layer** — CHECK constraints, foreign keys, and triggers enforce the
  business rules (for example, only trained and qualified caregivers may apply, and ratings are only
  allowed on completed visits by the owning client).
- **"One accepted application per request"** enforced with a partial unique index, with a retained
  history when a caregiver is replaced.
- **Privacy by design (PDPA)** — views mask client identity and address before a caregiver is
  accepted, revealing full details only to the accepted caregiver.
- **Derived values kept out of storage** — figures such as age and visit duration are computed in
  views rather than stored, to avoid redundancy.

---

## Business rules

The database protects the business by refusing data that breaks these rules:

- A caregiver can take a job only if they are active and hold every qualification the request requires.
- A client can request care for an elderly person only if they are authorised to act for that person.
- A client can rate a visit only after it is completed, and only a visit that is their own.
- A request can have only one accepted caregiver at a time; replacing one keeps the old record for history.
- A visit can be rated once, and a rating must be between 1 and 5.
- A caregiver can clock in only when their location has been verified.
- Dates and times must make sense (a visit cannot end before it starts).

Workflow order (such as the visit moving from scheduled through to completed) is handled in the
transaction logic, while the database stays the guardian of who may do what and what valid data looks
like.

---

## Getting started

Requires PostgreSQL 14 or newer. Create a database, then run `01_schema.sql` to build the structure,
followed by `02_seed_data.sql` to load the sample data.
