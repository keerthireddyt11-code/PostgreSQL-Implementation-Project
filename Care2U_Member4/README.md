# Care2U Member 4 handoff

## Group report integration

- Copy Sections 9 and 12 from `Care2U_Task4_Task6_Report.docx` into the consolidated report.
- Merge the Member 4 AI Usage Declaration into the group appendix.
- `Task6/` contains seven SQL scripts. `Evidence/` contains the original pgAdmin screenshots, including separate clock-in and clock-out results.

## Reproduce the transaction demonstration

1. Create an empty demonstration database in PostgreSQL. The recorded run used PostgreSQL 18 and pgAdmin.
2. Run [01_schema_latestv2.sql](https://github.com/keerthireddyt11-code/PostgreSQL-Implementation-Project/blob/fd5e3a3901001c77914c53045745b5f84a559c4d/01_schema_latestv2.sql), then [02_seed_data_latestv3.sql](https://github.com/keerthireddyt11-code/PostgreSQL-Implementation-Project/blob/fd5e3a3901001c77914c53045745b5f84a559c4d/02_seed_data_latestv3.sql). The first script drops and rebuilds the `care2u` schema in the connected database. A clean load gives 21 tables, 50 requests, 93 applications, 118 visits and 81 ratings.
3. Execute each whole file once in the order below. Use one file per pgAdmin Query Tool tab. Each file ends with a query that displays the evidence for that step.

| Order | File | Expected result on a fresh seed |
|---|---|---|
| 1 | `Task6/01_submit_request.sql` | Request 51 is `open` with its service and mandatory qualification. |
| 2 | `Task6/02_apply_for_request.sql` | Application 94 for request 51 is `pending`. |
| 3 | `Task6/03_accept_application.sql` | Application 94 is `accepted`, request 51 is `assigned`, and visit 119 is `scheduled`. |
| 4a | `Task6/04a_clock_in.sql` | Visit 119 is `in_progress` after a simulated verified clock-in at 09:05 SGT. |
| 4b | `Task6/04b_clock_out.sql` | Visit 119 is `awaiting_summary` after a simulated clock-out at 10:55 SGT with 110 elapsed minutes. |
| 5 | `Task6/05_submit_visit_summary.sql` | One update records the summary fields on visit 119 and sets its status to `completed`. |
| 6 | `Task6/06_submit_rating.sql` | Client 22 records a score of 5 for visit 119. The clean run produces rating 82. |

With extra inserts or a different seed, use the IDs returned by the preceding step to update the target IDs in the remaining scripts. If a Query Tool tab shows SQLSTATE `25P02`, roll back the failed transaction and check the committed state before retrying.

The service window starts at 09:00 SGT on the day after the first script runs. Clock-in and clock-out are simulated from that window, and the later scripts derive their timestamps from the preceding events. The expected payout is an illustrative per-visit quote. The actual payout formula remains open.

## Verify the masked job board

```sql
SELECT *
FROM care2u.v_job_board
ORDER BY request_id
LIMIT 5;
```

The job-board figure shows the columns exposed for open requests, including client initials and the two-digit postal sector.
