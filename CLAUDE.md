# Clinic no-show metrics take-home

Builds `clinic_daily_metrics` (one row per clinic per local appointment date) from
`data/booking_events.csv` and `data/clinics.csv` using dbt + DuckDB. README.md
has the brief and the column definitions; NOTES.md records the decisions.

## Ground rules

- `python run.py` must build from a clean clone and write
  `output/clinic_daily_metrics.csv`. It is graded against a **different dataset
  with the same columns** on a UTC machine: never hard-code values from this data.
- Keep patient identifiers out of the output.
- About an hour of work: don't over-engineer.
- The data is fabricated. Don't use outside knowledge of any real company's data.

## Working conventions

- Follow dbt's best practices: `stg_` (rename/cast only), `int_` (one transformation
  each, named `int_<entity>_<what it does>`; readability beats a strict verb
  suffix, e.g. `int_bookings_outcome`), marts named for the business entity.
  Import CTEs at the top, a `final` CTE at the bottom. Lowercase SQL.
- One `.yml` per model, holding its description, data tests and unit tests.
- TDD: write the dbt `unit_tests` for a behaviour first, watch them fail
  (`dbt build --select <model>`), then write the SQL. One behaviour per test.
- Unusual data is handled in SQL *and* surfaced by a `severity: warn` data test,
  so it shows in the build log without failing the build.
  Error-severity tests only where the SQL guarantees the rule (e.g. keys after
  deduplication): one bad row in an unseen dataset must never stop the output.
- Sources are read as text; staging does the casting.
- Commit in small chunks: one model with its tests per commit.

## Commands

```bash
source .venv/bin/activate
python run.py                       # full build + export
python check_output.py              # shape check only
python scripts/verify_numbers.py    # recomputes the numbers in plain Python and diffs
cd dbt_project && dbt build --select <model> --profiles-dir .
```

## Data decisions (see NOTES.md for why)

- Duplicate events (same booking, type, occurred_at, appointment_start) are
  resends: keep the earliest ingested.
- Order events by `occurred_at` (not `ingested_at`; reschedules arrive late).
- Appointment = latest `appointment_start` by `occurred_at`; date is local to the
  clinic's IANA timezone.
- Outcome = latest terminal event; bookings with no outcome still count in
  `total_bookings`.
- "Now" is the extract time (latest `ingested_at`), never the machine's clock.
  `outcomes_overdue` warns on bookings with no outcome more than 24h before it.
- Lead time = first `booked` → final appointment, in fractional days, clipped at 0,
  averaged over all bookings including cancelled ones. With no `booked` event,
  measure from the earliest event (a lower bound) so the average is never blank.
- Bookings at clinics missing from `clinics.csv` are excluded (no timezone).
