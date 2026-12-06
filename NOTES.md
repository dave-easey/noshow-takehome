# Notes

**Who did what.** I worked with Claude Code (Claude Opus) as my agent. In these
notes, **"I" means me** and **"Claude" means the agent**. Each decision is
tagged with who made it:

- **Me**: I decided or asked for it.
- **Claude → me**: Claude proposed it and I approved it.
- **Claude**: Claude decided it while carrying out a request of mine.

Claude drafted most of this file from our session. _TODO (me): review every
**Claude** tag and either confirm it or change it._

## How I approached it

0. **Set the agent up before any code (me).** My opening prompt told Claude to:
   - create a private repo, copy in the starter and get the dbt environment
     running;
   - treat the data as fabricated and self-contained, using no prior
     knowledge, other repos or internal tools;
   - read the README and follow its ground rules;
   - run a structured interview (the `grilling` skill) to brainstorm the
     approach before building, with me making the decisions;
   - **profile the datasets programmatically first** (oddities, outliers,
     nulls) so we could choose how to handle each;
   - follow dbt's best practices (I linked them), keeping one idea or
     calculation per model, named appropriately;
   - develop **test-first with dbt unit tests** (I linked an article on TDD
     for dbt);
   - write human-readable, maintainable code and commit in small,
     understandable chunks.

   The project's `CLAUDE.md` captures these rules for the agent.
1. **Profiling (Claude).** Ad-hoc DuckDB queries over the raw CSVs, looking for
   nulls, duplicates, orphaned keys, lifecycle violations, ordering problems and
   timezone edge cases. The findings fed into the interview.
2. **Decision interview (Claude → me).** Claude presented the profiling results
   and 11 numbered decisions, each with a recommendation. I accepted most and
   overrode some. The calls are attributed below. Nothing was built until I
   said go.
3. **Test-first build (Claude).** For each model, Claude wrote dbt
   `unit_tests` for one behaviour at a time, watched them fail, then wrote the
   SQL. Each model, with its tests, is one commit. The model layout was
   **Claude → me**:

   | Model | Does one thing |
   | --- | --- |
   | `stg_clinics`, `stg_booking_events` | Trim, blank → null, lower-case `event_type`, cast types |
   | `int_booking_events_deduplicated` | Removes resent events; drops `patient_id` |
   | `int_bookings_first_booked` | When each booking was first made |
   | `int_bookings_current_appointment` | Each booking's final appointment time and clinic |
   | `int_bookings_outcome` | How each booking ended |
   | `int_bookings` | One row per booking: local date, lead time, outcome |
   | `clinic_daily_metrics` | Aggregates to clinic × local date |

   **Naming (me).** Names favour readability over dbt's suggested
   `int_<entity>_<verb>` pattern: `int_bookings_outcome` reads better than
   `int_bookings_outcome_resolved`. `int_bookings` does the final per-booking
   join plus two small calculations (local date, clipped lead time). Splitting
   it further would be over-engineering for this brief.
4. **Defending against unusual data (me, then Claude).** I asked that the SQL
   "defend or at least test for unusual data". Claude handles each oddity in a
   model and also counts it with a `severity: warn` data test
   (`dbt_project/tests/data_quality/`). That way a different dataset shows its
   quirks in the `dbt build` log without the build failing.
5. **Independent review (me).** When the build was done, I had Claude run a
   separate review agent against the original requirements. It got only the
   README and the repo, with instructions to scrutinise every decision and hunt
   for edge cases. Its findings and fixes are below.
6. **My follow-up questions (me).** After the review I asked:
   - how bookings with no outcome were handled;
   - whether any data was future-dated;
   - to handle the case where `avg_lead_time_days` could come out blank.

   Each led to changes, described below.

## Judgement calls and assumptions

What the profiling found in the sample (16,273 bookings, 37,098 events), and what we did about it:

- **Resent events (166). Claude → me.** Some events appear twice, identical
  except for `event_id` and a later `ingested_at`. That explains every booking
  with two `booked` events (84) and two outcome events (73). Events matching on
  booking, type, `occurred_at` and `appointment_start` are treated as one event,
  keeping the earliest-ingested copy.
- **Late-arriving reschedules. Claude → me.** 266 reschedules were ingested more
  than a day after they happened. Events are ordered by `occurred_at`, not
  `ingested_at`. For 484 bookings the two orderings give a different final
  appointment, and every arrival and no-show lines up (within 3 hours) with the
  `occurred_at` answer. Ties go to the later-ingested event.
- **Local dates. Claude → me.** `appointment_date` is the final appointment
  converted to the clinic's IANA timezone, which handles daylight saving
  (Melbourne and Adelaide left DST on 5 April 2026). 2,539 bookings (16%) fall
  on a different date than a naive UTC date would give.
- **Unknown clinic (`C999`, 48 bookings, 105 events). Claude → me.** Not in
  `clinics.csv`, so there's no timezone and no reliable local date. These are
  **excluded** and reported by a warning-level `relationships` test. If the
  clinic is real, the fix is to add it to `clinics.csv`, not to guess its
  timezone.
- **Bookings with no outcome (198, about 1.2%).** These have no cancelled,
  arrived or no-show event. They're spread across all 12 clinics and across
  2 March to 24 April.
  - **How they're handled (Claude → me):** they **count in `total_bookings`**,
    because they were booked for that date. They count in none of `cancelled`,
    `attended` or `no_shows`, so on those dates the outcomes add up to less than
    the total. `check_output.py` allows that, since it only checks `<=`.
  - **No effect on `no_show_rate`.** It only uses attended and no-shows, so an
    unknown outcome isn't treated as either.
  - **Included in `avg_lead_time_days`.** Lead time describes the booking, not
    its outcome.
  - **Why the feed probably lost them (found by Claude after I asked):** every
    one of these appointments is at least 3 days before the extract time (the
    latest `ingested_at`, 2026-04-27 10:47 UTC). In the sample, arrivals and
    no-shows are recorded within 3 hours of the appointment. So they're missing,
    not still due.
  - **Alternatives considered:**
    - Treating them as no-shows would inflate the rate with a guess.
    - Dropping them would under-count what clinics actually had booked.
  - **Overdue outcomes warning (Claude → me).** The `outcomes_overdue` test
    flags any booking with no outcome whose appointment is more than 24 hours
    before the extract time. It flags all 198 here. The grace period can be
    changed with `--vars '{outcome_grace_hours: N}'`.
- **Future-dated data (I asked; Claude checked).** There's none in the sample.
  The latest appointment (2026-04-26 13:45 UTC) is before the extract time, and
  no event is dated after its own ingestion. A different dataset might have
  appointments that haven't happened yet. They would:
  - appear on their dates with `total_bookings` set and outcome counts of 0, which
    is right for a clinic's calendar ("how many are booked");
  - have a blank or partial `no_show_rate`, based only on bookings that have
    an outcome, so the rate isn't dragged down;
  - not trip `outcomes_overdue`, because only appointments more than 24 hours
    before the extract time count. Claude checked this with an appointment after
    the extract time, one 2 hours before it and one 3 days before it: only the
    last was flagged.

  "Now" is always the extract time, never the machine's clock. That keeps the
  output and the warnings the same whenever the build runs. It matters here,
  because the real date is months after this data was extracted.
- **Lead time.**
  - **Definition (Claude → me):** measured from the *first* `booked` event to the
    *final* appointment time, in fractional days.
  - **Cancelled bookings are included (me).** The average covers every booking on
    the date, including cancelled ones and ones with no outcome. The definition
    says "each booking", and lead time describes the booking, not its outcome.
  - **Negative lead times are clipped to 0 (me).** Claude had recommended leaving
    them as they were. I overrode that. _TODO (me): my reasoning._ They are
    counted by a warning test, and there are none in the sample.
- **Cancellations after the appointment start (171, about 8%). Claude (raised by
  the review).** These were recorded up to 3 hours after the appointment was due
  to start. Every other cancellation is at least 10 minutes before. They could be
  late cancellations or disguised no-shows.
  - They're **counted as cancelled**, the literal reading of the event, rather
    than reinterpreting the feed. A warning test reports how many there are.
  - Counting them as no-shows instead would raise the network no-show rate from
    about 6.9% to about 8%. That's worth raising with whoever owns the feed.
- **Rounding. Claude.** `no_show_rate` to 4 dp, `avg_lead_time_days` to 2 dp, as
  the README suggests. The rate is blank when attended + no-shows is 0.

Defensive choices for a different dataset. None of these happen in the sample,
and each has a unit test and a warning test. I asked for the SQL to defend
against unusual data; Claude chose the specific handling.

- Sources are read as **text and cast in staging**, so auto-detection can't change
  types (e.g. an all-empty column, or IDs that look numeric losing leading
  zeros). **Claude → me.**
- **Conflicting outcomes:** the latest by `occurred_at` wins. **Claude → me.**
- **No `booked` event. I asked for this to be handled; Claude chose how.** The
  booking still counts if a reschedule gives it an appointment time.
  - Its lead time is measured from its **earliest event of any type**. The
    booking must have existed by then, so this is a lower bound.
  - A blank lead time would have left `avg_lead_time_days` blank on any date
    where every booking had lost its `booked` event. That breaks the output
    contract, because `check_output.py` requires a number. Defaulting to 0
    would be made up.
  - These rows are flagged `is_estimated` and counted by a warning test.
  - With no appointment time at all, the booking is dropped.
- **Events after the outcome** are flagged. **Claude.** The outcome still
  stands: a reschedule after a cancellation moves the booking to the new date
  but leaves it counted as cancelled, rather than reopening it.
- **Bookings naming several clinics** are flagged. The clinic on the latest
  appointment change is used. **Claude → me.**
- **Unknown event types** are flagged and ignored. **Claude → me.**
- **The changes below came from the review. Claude.**
  - **Unusable events** (no `booking_id`, or no parseable `occurred_at`) are
    dropped in staging and counted by a warning test. Unparseable appointment
    times become blank, so that event doesn't set an appointment.
  - **Clinic data problems.** A repeated `clinic_id` keeps one row, preferring
    one with a valid timezone. A missing or invalid timezone (not an IANA name)
    is treated like an unknown clinic, so its bookings are excluded. Both are
    warned about.
  - **Null keys** (missing `event_id` or `clinic_id`, reused event IDs) produce
    warnings, not build failures.
- **Whitespace** in IDs and event types is trimmed, and `event_type` is
  lower-cased. ID casing is left alone: treating `c001` as `C001` would be a
  guess. **Claude.**

## Where the AI got it wrong, and how I caught it

_TODO (me): rewrite in my own words. Claude's draft of what happened, with who
caught each problem:_

- **Committed a broken build. Caught by Claude.** The first source config failed:
  dbt-duckdb passes `external_location` through Python `str.format`, so the
  struct braces broke it. Claude's command piped the build into `tail` and then
  `&& git commit`, so the pipe hid the failure and it committed anyway. Claude
  noticed the failure in the output and amended the commit before pushing.
  After that, commits only ran on a separate step after a green build.
- **Wrong fix for unit-testing an external source. Caught by Claude.** dbt can't
  look up columns for a `read_csv` source. Claude first declared the source
  columns in YAML, which didn't help. It switched to `format: sql` fixtures for
  the staging tests.
- **A silent no-op edit. Caught by Claude.** One Python edit ran under a pyenv
  shim for a Python version that isn't installed, so it did nothing. Caught
  because the file printed straight afterwards was unchanged.
- **`greatest()` and nulls. Caught by the test-first approach I asked for.** The
  first `int_bookings` clipped lead time with `greatest(x, 0)`. DuckDB's
  `greatest` ignores nulls, so bookings with no `booked` event got 0 instead of
  blank. The unit test, written before the SQL, caught it.
- **A verification query in the wrong timezone. Caught by Claude.** A sanity
  query reported only 24 bookings changing date between UTC and local time.
  That contradicted the ~3,300 seen in profiling. The ad-hoc DuckDB session had
  picked up the laptop's Melbourne timezone. In UTC the figure was 2,539. The
  model wasn't affected, because `AT TIME ZONE` with a named zone doesn't depend
  on the session.
- **Brittle staging tests. Caught by the independent review I asked for.** Claude
  added error-severity `not_null` and `unique` tests to staging, contradicting
  its own "warn, don't fail" rule. On the graders' unseen dataset, one null key
  would have aborted the build and written no file.
- **A wrong statistic. Caught by the independent review.** An earlier draft of
  these notes said "93 reschedules don't change the appointment time". That came
  from a profiling query run before deduplication, so it counted resends. The
  real figure is 0.
- **Missed a planted quirk. Caught by the independent review.** Claude's
  profiling didn't spot the 171 cancellations recorded after the appointment
  start.
- **A gap in the output contract. Caught by me.** Claude's first version left
  `avg_lead_time_days` blank when no booking on a date had a `booked` event.
  Claude only listed that as a follow-up idea. I had it handled before
  submission.
- **Unclear handling of missing outcomes and future data. Raised by me.** Claude
  had handled bookings with no outcome, but hadn't checked whether they were
  overdue or still due. My questions led to the extract-time check and the
  `outcomes_overdue` warning.

## How I checked the numbers

- **Unit tests (Claude, test-first as I asked).** dbt `unit_tests` cover the
  behaviour of every model: 43 tests. Most were written before their SQL. A few
  were added after the review to cover behaviour that was already implemented.
- **Data tests (Claude).** Uniqueness and not-null on every model's key,
  accepted values on outcome, and the grain test that came with the project.
- **Reconciliation at each step (Claude)** against the profiling:
  - 166 rows removed by deduplication;
  - 198 bookings with no outcome;
  - outcome counts equal to raw counts minus duplicates;
  - 16,273 − 48 (C999) = 16,225 bookings in the output.
- **An independent re-implementation (Claude).** `scripts/verify_numbers.py`
  recomputes the output from the raw CSVs in plain Python (`csv` + `zoneinfo`,
  no SQL) and compares every cell: **0 differences across 536 rows**. To show it
  would catch real mistakes, Claude ran copies with deliberate bugs. Using UTC
  dates gave 1,634 differences, and ordering by `ingested_at` gave 1,477. It
  re-implements the same decisions, so it checks the implementation, not the
  decisions.
- **A broken-data run from a clean clone (Claude).** Claude appended one booking
  per edge case to the sample: conflicting outcomes, an event after
  cancellation, no `booked` event, a negative lead time, two clinics, messy
  whitespace and casing, an unknown event type, and a date with only
  cancellations. In a fresh clone, all 8 warning tests fired, `check_output.py`
  passed, and the independent check found 0 differences.
- **An independent review (me: requested and scoped; carried out by a separate
  agent).** It found:
  - error-severity staging tests that would abort the build, writing no output,
    on a single null key or duplicate clinic row;
  - the undocumented late cancellations;
  - the wrong statistic.

  All are fixed. A second broken-data run covered null `occurred_at`,
  `booking_id`, `event_id` and `clinic_id`, a reused `event_id`, a malformed
  timestamp, a duplicate clinic, invalid and blank timezones, and a BOM. It now
  finishes with warnings, and the output is unchanged.
- **Network sense-check (Claude).** 16,225 bookings, 2,104 cancelled, 12,964
  attended, 959 no-shows. That's a 6.9% network no-show rate, which is plausible
  for GP appointments.
- **My own checks (me).** _TODO: add anything I checked by hand, e.g. spot-checking rows._

## What I'd do with another hour

_Claude's suggestions. TODO (me): edit, cut or add._

- **Show pending and overdue bookings in the output.** The overdue split is
  only a warning for now, because the output contract fixes the columns. With
  that contract relaxed, `pending` and `outcome_missing` columns would make
  `total_bookings` add up and show clinics where the feed has gaps.
- **Expose estimated lead times.** Lead times measured from a fallback event are
  flagged in `int_bookings_first_booked`, but not surfaced in the output. A count
  per row would show where `avg_lead_time_days` is understated.
- **Make it incremental, with a lookback window.** Late reschedules move bookings
  between dates, so an incremental build would need to reprocess roughly a
  week of appointment dates (sized from the ingestion-lag distribution).
- **Follow up on `C999`** with whoever owns `clinics.csv`. 48 bookings are
  currently dropped.
- **Follow up on late cancellations** with whoever owns the feed: are they
  disguised no-shows?
- **Run CI on every push**: `dbt build`, `check_output.py` and `verify_numbers.py`.

## Agent configuration

- **`CLAUDE.md`** (in the repo): project rules and data decisions for the
  agent, written by Claude from my instructions and our decisions.
- **Skills used:**
  - `grilling`, for the decision interview;
  - `superpowers:requesting-code-review`, for the independent review agent;
  - TDD guidance, from my prompt and the article I linked.
- **Transcript:** _TODO: export with `/export` and commit._
