# Care2U Member 4 handoff

## Group report integration

- Copy Section 9 and Section 12 from `Care2U_Task4_Task6_Report.docx` into the consolidated report.
- Merge the Member 4 AI usage entry into the group’s AI Usage Declaration.
- The Word file includes seven pgAdmin figures. The original PNG screenshots are in `Evidence/`. The seven numbered SQL files are in `Task6/`.

## Reproduce the transaction demonstration

1. Create an empty demonstration database in PostgreSQL. The walkthrough used PostgreSQL 18 and pgAdmin.
2. Load Member 3’s [schema script](https://github.com/keerthireddyt11-code/PostgreSQL-Implementation-Project/blob/544ad8b78581f704219329d763a980c7a767c7b8/01_schema%20%281%29.sql), then the [sample-data script](https://github.com/keerthireddyt11-code/PostgreSQL-Implementation-Project/blob/544ad8b78581f704219329d763a980c7a767c7b8/02_seed_data%20%281%29.sql). The schema script drops and rebuilds the `care2u` schema in the connected database.
3. Execute each whole file once, in order, using one file per pgAdmin Query Tool tab. The final statement of each file returns evidence for that step.

| Order | File | Expected result on a fresh seed |
|---|---|---|
| 1 | `Task6/01_submit_request.sql` | Request 51 is `open` and has its service and mandatory qualification. |
| 2 | `Task6/02_apply_for_request.sql` | Application 92 for request 51 is `pending`. |
| 3 | `Task6/03_accept_application.sql` | Application 92 is `accepted`, request 51 is `assigned`, and visit 118 is `scheduled`. |
| 4a | `Task6/04a_clock_in.sql` | Visit 118 is `in_progress` with a simulated verified clock-in at 09:05 SGT. |
| 4b | `Task6/04b_clock_out.sql` | Visit 118 is `awaiting_summary` after a 10:55 SGT clock-out, with 110 elapsed minutes. |
| 5 | `Task6/05_submit_visit_summary.sql` | Visit 118 has one summary and is `completed`. |
| 6 | `Task6/06_submit_rating.sql` | Client 22 records a score of 5 for visit 118. |

The files use IDs from the recorded run. With a modified seed or after extra inserts, match the request, application, and visit IDs to the preceding outputs before using the next file. Sequence values can advance on failed inserts. If a Query Tool tab shows SQLSTATE `25P02`, roll back that tab’s failed transaction and check the committed state before retrying.

The service date, location-verification result, care observations and rating are demonstration data. The expected payout is an illustrative per-visit quote. The scripts record visit duration inputs and reuse the duration view. Actual payout calculation requires a pricing policy.

## Verify the masked job board

Use the following read-only query after loading the sample data:

```sql
SELECT *
FROM care2u.v_job_board
ORDER BY request_id
LIMIT 5;
```

The Task 4 screenshot shows the columns exposed by this view. It demonstrates field masking for open requests. Identity-based permissions for full details are outside the demonstrated controls.
