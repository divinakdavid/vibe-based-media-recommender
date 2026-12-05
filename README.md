# Media Tracker: a vibe-based media recommender database

A MySQL database for finding books, TV shows, movies, podcasts and songs by **vibe**. Users tag media
with vibes such as *cozy* or *melancholy*, track and review what they consume, follow friends and
join groups that recommend media. Picking one item can suggest items of other types that share its vibes.

This repository contains the conceptual design (ERD), the normalisation and minimal-basis write-ups, and the
relational implementation as SQL (DDL, constraints, sample data, data loading, queries, tests).

![ERD](media-tracker/docs/erd/erd_full.png)

## Requirements

- **MySQL 8.0.16 or newer.** Older versions accept `CHECK` constraints but silently ignore them.
  Check with `SELECT VERSION();`
- The `mysql` command-line client **or** MySQL Workbench. No other software is needed.

## Repository structure

```
.
├── README.md
├── .gitattributes                      keeps the CSV files on Unix line endings
├── .gitignore
├── scripts/
|   ├── security_tests.sh               51 PASS/FAIL checks, logging in as each account
|   ├── isolation_test.sh               two sessions at READ COMMITTED and REPEATABLE READ: what each sees
|   ├── binlog_restore_test.sh          backup + binary-log replay: recovered rows match the expected rows
└── media-tracker/
    ├── data/                           CSV files read by load_csv.sql
    │   ├── media.csv, books.csv, movies.csv, songs.csv, has_tag.csv
    ├── docs/
    │   ├── erd/erd_full.png            final entity-relationship diagram (also as erd_full.svg)
    │   ├── erd/erd_old.png             the original Sprint 1 ERD, before the changes
    │   ├── minimal_basis.md            minimal basis of the FDs (28 FDs), worked examples and 3NF synthesis
    │   |── normalisation.md            FDs, keys and BCNF / 3NF / 4NF checks for all 18 tables
    |   |── security.md                 who may do what: accounts, privileges, the grant diagram
    |   |── acid.md                     ACID: add_media, isolation levels (and the one chosen), logging and recovery
    ├   └── query_algorithms.md         indexes, B+-tree I/O costs, logical plans and selection pushdown, with a lecture-style summary
    └── sql/
        ├── run_all.sql                 builds the database, then runs the safe demos and the integrity audit
        │
        ├── setup.sql                   creates the media_tracker database
        ├── drop_all.sql                drops all tables (clean slate)
        ├── schema_users_groups.sql     users, friends, user_groups, member_of
        ├── schema_media.sql            media, books, tv_shows, movies, podcasts, songs, tv_episodes,
        │                               podcast_episodes, tag, has_tag, and the view media_with_type
        ├── schema_activity.sql         tracks, reviews, review_tags, recommends
        ├── checks.sql                  27 CHECK constraints
        ├── triggers.sql                10 triggers: each media item is in exactly one child table
        ├── indexes.sql                 3 secondary indexes: media.title, media.release_year, tracks.media_status
        ├── recommend.sql               ranked recommendations: the procedures recommend_media and score_recommendations
        ├── add_media.sql               the procedure add_media(): a media row, its child row and its vibes in one transaction
        ├── security.sql                3 views and 5 accounts with GRANTs (needs an administrator account)
        ├── seed_data.sql               sample data for every table
        │
        ├── crud_operations.sql         INSERT / UPDATE / DELETE on every table
        ├── queries.sql                 basic joins, filtering and sorting
        ├── sfw_queries.sql             SELECT-FROM-WHERE queries (complex conditions, constraints as queries, self-join, DML)
        ├── sfw_tests.sql               PASS/FAIL checks for sfw_queries.sql (rolls itself back)
        ├── grouping_queries.sql        Grouping & Aggregation: DISTINCT, GROUP BY + COUNT, ANY_VALUE, WHERE vs HAVING, MIN/MAX/SUM/AVG of durations, OLAP-style report
        ├── grouping_queries_tests.sql  PASS/FAIL checks for grouping_queries.sql (27 checks, read-only)
        ├── subquery_queries.sql        Sub-queries: IN / NOT IN, EXISTS / NOT EXISTS, ALL, WITH, correlated sub-queries, sub-queries in the SELECT list, an aggregate over an aggregate
        ├── subquery_tests.sql          PASS/FAIL checks for subquery_queries.sql and rewrite_queries.sql (29 checks, read-only)
        ├── rewrite_queries.sql         3 sub-queries rewritten as joins (IN, NOT EXISTS, correlated AVG)
        ├── advanced_queries.sql        10 queries: how foreign keys affect INSERT / UPDATE / DELETE, and how NULLs change query results
        ├── advanced_tests.sql          PASS/FAIL checks for advanced_queries.sql (22 checks, rolls itself back)
        ├── alter_table.sql             ALTER TABLE demo: add a column, fill it, remove it
        ├── integrity_audit.sql         counts orphaned rows for every foreign key, and checks each media item is in one child table
        ├── check_tests.sql             25 statements that are meant to be rejected by the constraints and triggers
        ├── constraint_tests.sql        27 PASS/FAIL checks: the triggers and the 7 newest (missing in Sprint 2 & security related) CHECK constraints
        ├── recommend_tests.sql         PASS/FAIL checks for recommend.sql (17 checks, rolls itself back)
        ├── add_media_tests.sql         14 PASS/FAIL checks: a good call adds exactly 2 rows, a failing call changes none
        ├── log_recovery.sql            worked undo/redo recovery from a log: recovered rows match the expected rows
        ├── fk_tests.sql                tests every ON DELETE / ON UPDATE policy (RESTRICT refusals and CASCADEs)
        ├── normalisation_tests.sql     8 tests showing the normal-form claims hold (no redundancy or anomalies)
        ├── minimal_basis_tests.sql     23 checks that the minimal basis holds, is enforced and cannot be made smaller
        ├── load_10k.sql                adds ~10,000 generated media items (and users, tags, tracks) for EXPLAIN testing
        ├── query_algorithms_tests.sql  needs load_10k.sql: indexes before/after, B+-tree inputs, rewrites, pushdown (21 checks)
        ├── security_cleanup.sql        drops the five accounts created for security tests
        ├── load_csv.sql                loads new rows from ../data/*.csv
        └── queries_stretch.sql         optional recommendation queries (GROUP BY, COUNT, NOT EXISTS)
```

## Quick start (about one minute)

From the repository root:

```bash
cd media-tracker/sql
mysql -u root -p
```
```sql
SOURCE run_all.sql;
```

This creates the `media_tracker` database, builds the 18 tables and one view, adds the constraints, the
three indexes and the sample data, then runs the CRUD, query, ALTER TABLE, SELECT-FROM-WHERE, grouping, sub-query, rewrite and advanced SQL demos with their tests, and the integrity audit. It prints their results
and finishes with no errors. The last table it prints is the audit: every `violations` value must be `0`.
It is safe to run again: it drops and rebuilds everything first (so it deletes the data in these tables).

**Check that it worked:**
```sql
USE media_tracker;
SHOW TABLES;                                   -- 18 tables and the view media_with_type
SELECT username FROM users;                    -- muskan, divina, grace
SELECT CONSTRAINT_NAME FROM information_schema.CHECK_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'media_tracker';     -- 20 rows
```

**MySQL Workbench:** `SOURCE` is not supported there. Open each file and run it (lightning-bolt button)
in this order: `setup` → `drop_all` → `schema_users_groups` → `schema_media` → `schema_activity` →
`checks` → `indexes` → `recommend` → `seed_data`. After that, `crud_operations`, `queries`, `alter_table`, `sfw_queries`, `grouping_queries`,
`subquery_queries`, `rewrite_queries`, `advanced_queries`, their `_tests` files and `integrity_audit` can be run in any order.

## What each script does

| Script | What to expect |
|---|---|
| `crud_operations.sql` | Inserts demo rows into all 18 tables (ids 801 and up), updates them, then deletes them. The database ends exactly as it began (3 users, 7 media items). |
| `queries.sql` | Three read-only queries: *pick a vibe* (media of every type with a given tag), *group picks* (what each group recommends and who created it) and the *episodes* of a TV show. |
| `sfw_queries.sql` | Sprint 2, SELECT-FROM-WHERE. Each query lists its English question, output schema, source tables, predicates and expected result. Section 8 is an UPDATE that is rolled back. |
| `sfw_tests.sql` | Runs every query in `sfw_queries.sql` and prints `PASS`/`FAIL` against the expected result. Runs in a transaction and rolls back, so it can be rerun. Run with `mysql -u root -p -t < sfw_tests.sql`. |
| `grouping_queries.sql`| Grouping & Aggregation, read-only. Each query lists its English question, output schema, source tables, predicates and expected result: `DISTINCT` removing duplicates from a 3-constraint search, `GROUP BY` + `COUNT` ranking media by number of vibes, `ANY_VALUE` / `MIN` for columns not determined by the group, `WHERE` vs `HAVING`, and `MIN` / `MAX` / `SUM` / `AVG` / `COUNT` over durations and release years, and an OLAP-style report that groups by release era, media type and vibe. |
| `grouping_queries_tests.sql` | Runs every query in `grouping_queries.sql` and prints `PASS`/`FAIL` against the expected result. Read-only, so it can be rerun. Run with `mysql -t -u root -p < grouping_queries_tests.sql`. |
| `subquery_queries.sql` | Sprint 3, sub-queries, read-only. Each query lists its English question, its relational algebra, why a sub-query is needed and the expected result: `IN` nested three levels deep, `NOT EXISTS` and the `NOT IN` / `NULL` trap, "for all" questions, `ALL`, correlated sub-queries, sub-queries in the `SELECT` list, an average of counts, and a recommendation built with `WITH`. |
| `subquery_tests.sql` | Runs every query in `subquery_queries.sql` and prints `PASS`/`FAIL` against the expected result, then checks that each join in `rewrite_queries.sql` returns the same rows as its sub-query (29 checks). Read-only, so it can be rerun. Run with `mysql -t -u root -p < subquery_tests.sql`. |
| `advanced_queries.sql` | Advanced SQL, 10 queries, each with its expected result. Q1–Q5: how foreign keys affect `INSERT`, `UPDATE` and `DELETE` (a missing parent, `CASCADE` two levels deep, `RESTRICT` refusing a delete and a key change). Q6–Q10: how `NULL` changes results (three-valued logic, joins on a column with NULLs, `NOT IN` vs `NOT EXISTS`, a condition in `ON` vs `WHERE` of a `LEFT JOIN`, aggregates skipping NULL). Everything is rolled back, so no data changes. |
| `advanced_tests.sql` | Runs every query in `advanced_queries.sql` and prints `PASS`/`FAIL` against the expected result (22 checks). Rolls itself back, so it can be rerun. Run with `mysql -t -u root -p < advanced_tests.sql`. |
| `rewrite_queries.sql` | Three sub-queries from `subquery_queries.sql` and the join that replaces each: `IN` → `JOIN` + `DISTINCT`, `NOT EXISTS` → `LEFT JOIN … IS NULL`, a correlated `AVG` → a join to per-show averages. Each lists why the two are equivalent and its expected result. Read-only. Tested by `subquery_tests.sql` T10. |
| `indexes.sql` | Creates `idx_media_title`, `idx_media_release_year` and `idx_tracks_media_status`. Part of the build. |
| `recommend.sql` | Creates `recommend_media(username, media_id, limit)`, which shows ranked recommendations, and its helper `score_recommendations`. Part of the build. See below. |
| `recommend_tests.sql` | See below. |
| `add_media.sql` | Creates `add_media(type, title, year, summary, person, isbn, number, vibes, OUT id)`. See below. Part of the build. |
| `add_media_tests.sql` | See below. |
| `log_recovery.sql` | See below. |
| `load_10k.sql` | See below. |
| `query_algorithms_tests.sql` | See below. |
| `alter_table.sql` | `DESCRIBE reviews`, adds a nullable `rating` column with a 1–5 CHECK, fills it for one review, then drops it again. |
| `integrity_audit.sql` | Read-only. One row per foreign key (22) plus two checks on the media child tables, each with a `violations` count that must be `0`. |
| `check_tests.sql` | See below. |
| `fk_tests.sql` | See below. |
| `normalisation_tests.sql` | See below. |
| `minimal_basis_tests.sql` | See below. |
| `load_csv.sql` | See below. |
| `queries_stretch.sql` | Optional. Recommendations from a picked item, from viewing history and from friends, and the season and episode counts, which are derived by counting episodes. These use `GROUP BY`, `COUNT` and `NOT EXISTS`. |

### Ranked recommendations: `recommend.sql` and `recommend_tests.sql`

Pick an item and get a ranked list of **other types** of media that share its vibes:

```sql
CALL recommend_media('grace', 2, 3);   -- username, picked media_id (2 = Twin Peaks), how many to show
```

| rank_no | title | media_type | score | shared_vibes | friends_finished | groups_recommending |
|---|---|---|---|---|---|---|
| 1 | The Secret History | book | 85.00 | melancholy, mystery | 1 | 0 |
| 2 | Serial | podcast | 45.00 | mystery | 0 | 1 |
| 3 | Clair de Lune | song | 30.00 | melancholy | 0 | 0 |

Items the user already tracks are left out, whatever their status. The score (0–100) has three parts:

| Part | Points | Multiplied by |
|---|---|---|
| Vibes | 60 | shared vibes ÷ the picked item's vibes |
| Friends | 25 | followed people who *finished* it ÷ people followed |
| Groups | 15 | the user's groups that recommend it ÷ groups the user is in |

- **Ties:** for equal scores, the closer match wins (shared vibes ÷ the item's own vibes). Items that are
  still equal share a rank (`RANK()`) and are listed by title, then id. Above, four items tie for 3rd and one fits.
- **Boosts:** friends and groups never add an item that shares no vibe, but together (up to 40 points) they
  can lift an item above one that shares more vibes. The weights are a judgement call.
- **Invalid input:** an unknown user, an unknown item (or one with no type) or a limit below 1 is refused with an error.
- **Access:** the procedures run with the caller's own rights (`SQL SECURITY INVOKER`), and `security.sql`
  grants no account `EXECUTE` on them.

The tests run as part of `run_all.sql`. To run them alone, use the seed data only (no `load_csv.sql` or
`load_10k.sql`), from the `sql` folder:

```bash
mysql -t -u root -p < recommend_tests.sql
```

You should see an example list, then **17 result rows, every one ending in `PASS`**. They roll back every change.

### Testing the constraints: `check_tests.sql`

Each statement is *supposed* to be rejected, and its comment says which error to expect. Run it after
`seed_data.sql`, from the `sql` folder, with `--force` so the client continues after each error:

```bash
mysql --force -t -u root -p < check_tests.sql
```

You should see **24 errors and nothing else going wrong**: twenty-two `ERROR 3819` (CHECK violated), one
`ERROR 1452` (foreign key to a missing parent) and one `ERROR 1451` (delete blocked because a row is still
referenced). The file ends with queries showing the data is back to the seed data. In Workbench, run the
statements one at a time and expect a red error on every `TEST`.

### Testing referential integrity: `fk_tests.sql` and `integrity_audit.sql`

`fk_tests.sql` checks every `ON DELETE` / `ON UPDATE` policy. It builds its own rows (ids 951 and up), tries
to break the rules, deletes parents to trigger the cascades, and cleans up after itself. Run it after
`seed_data.sql`, from the `sql` folder:

```bash
mysql --force -t -u root -p < fk_tests.sql
```

You should see **7 errors** (four `ERROR 1451`: a group creator, a tag in use and a referenced id cannot be
deleted or changed; three `ERROR 1452`: a row cannot point at a missing parent), followed by **19 result rows
in which `rows_left` equals `expected` (0)**. Those rows show that deleting a user, group, media item or show
leaves no child rows behind.

Then run `integrity_audit.sql`: all 24 `violations` values must still be `0`, which shows the tests left no
orphaned rows. Each audit row is a relational algebra constraint (every child value must appear in its parent), written as a `LEFT JOIN … IS NULL` query.

### Testing the normal forms: `normalisation_tests.sql`

Eight tests show that the design has no redundancy or anomalies: a combined table is built only to compare
against (9 rows against our 6), then insertion, deletion and update are tried on the real tables, a multi-vibe
search is checked for duplicates, and MySQL is shown to reject a duplicate email. It runs inside a transaction
and rolls back at the end, so it changes no data. From the `sql` folder:

```bash
mysql -t -u root -p < normalisation_tests.sql
```

You should see **8 result tables, every one ending in `PASS`**. The reasoning behind them (keys, FDs, BCNF, 3NF
and 4NF) is in `media-tracker/docs/normalisation.md`.

### Testing the minimal basis: `minimal_basis_tests.sql`

Checks the minimal basis of the FDs (28 FDs) worked out in `media-tracker/docs/minimal_basis.md`. Every FD
holds in the data, every left side is a `PRIMARY KEY` or `UNIQUE` index, no left side can be made shorter
(rows the schema accepts break every shorter version), and MySQL rejects rows that would break an FD. It runs
inside a transaction and rolls back at the end, so it changes no data. From the `sql` folder:

```bash
mysql -t -u root -p < minimal_basis_tests.sql
```

You should see **23 rows, every one ending in `PASS`**: 13 for T1 (one per table that has FDs), then T2a–T2b,
T3a–T3d, T4a–T4c and T5.

### Testing grouping and aggregation: `grouping_queries_tests.sql`

Six things are shown, each with a query and a test (all SELECTs, so no data changes):

| # | Shows | Test |
|---|---|---|
| T1 | `DISTINCT` removes duplicate tuples | A search with 3 constraints (vibe in a list, released before 2000, not a song) returns 5 rows without `DISTINCT` and 3 with it; `DISTINCT` equals `GROUP BY` on the same columns |
| T2 | `GROUP BY` partitions tuples | `COUNT` of vibes per media item: The Secret History is the most popular with 3; the 7 groups' counts add up to all 14 has_tag rows |
| T3 | A column that is not functionally dependent on the GROUP BY columns needs an aggregate. | Selecting m.title while grouping by tag_id fails with ERROR 1055; `ANY_VALUE(m.title)` returns exactly one title per vibe, and t.name (which tag_id determines) needs none |
| T4 | `WHERE` filters tuples before grouping, `HAVING` filters groups after it | Same result when the condition is on a `GROUP BY` column; different results on a non-grouped column; `COUNT(*)` works in `HAVING` and fails in `WHERE` |
| T5 | Aggregation functions `COUNT`, `MIN`, `MAX`, `SUM`, `AVG`, `ANY_VALUE` | Duration summary per media type (movies and songs), episode statistics per show, `HAVING AVG(duration) > 50`, `WHERE duration < 60` before `COUNT` and `SUM`, oldest and newest release year per type |
| T6 | OLAP-style report: `GROUP BY` over three dimensions with several measures | Items, total and average running time for every release era × media type × vibe (13 cells, newest era and longest total first); the cell counts add up to all 14 has_tag rows and to the plain per-vibe counts; books have no duration, so their SUM/AVG are NULL, not 0 |

```bash
mysql -t -u root -p < grouping_queries_tests.sql
```

You should see 27 result rows, every one ending in PASS. T3a and T4d are the statements MySQL must reject: they are run for real, a helper procedure catches the error, and the last column shows MySQL's error message. They PASS because that is the error expected, so no --force is needed.

### Testing sub-queries: `subquery_tests.sql`

`subquery_queries.sql` answers questions about the data that need a query inside a query. Each is checked by a
test, and all are SELECTs, so no data changes. Run `subquery_tests.sql` after `seed_data.sql` and **before**
`load_csv.sql` (loading the CSV adds media, which changes the answers); `run_all.sql` already does this.

| # | Shows | Test |
|---|---|---|
| T1 | `IN` / `NOT IN`: one sub-query feeds the condition of another | Media with a vibe muskan used in a review (three levels deep), minus what she already reviewed |
| T2 | Negated existential conditions: `NOT EXISTS` | Media nobody tracks and users with no review; a `NOT IN` list containing one `NULL` returns no rows at all while `NOT EXISTS` does not; `LEFT JOIN … IS NULL` gives the same answer |
| T3 | "For all" questions: a double `NOT EXISTS` | Groups that recommend every TV show (one) and every movie (none), checked against a `COUNT` version |
| T4 | `ALL` | The most-used vibe (`>= ALL` the counts); items released before every movie (`< ALL`) |
| T5 | Correlated sub-queries | Episodes longer than the average of their own show; media released after the average year of their own type; `EXISTS` inside `EXISTS` |
| T6 | Sub-queries in the `SELECT` list | Finished items and reviews per user (users with none still appear); vibes and trackers per item; a plain join keeps only 3 of the 7 items |
| T7 | Multiple aggregations | Average number of vibes per media type (an average of counts); the type with the highest average (`WITH` + `ALL`) |
| T8 | `WITH`: named steps | Items finished by someone a user follows and not yet tracked by them: one for grace, none for muskan |
| T9 | Nothing changed | users, media and has_tag keep their seed row counts |
| T10 | Sub-queries rewritten as joins (`rewrite_queries.sql`) | Each join returns exactly the same rows as its sub-query, compared row for row: `IN` → `JOIN` + `DISTINCT` (and without `DISTINCT` the join repeats items with two matching tags, 8 rows instead of 5); `NOT EXISTS` → `LEFT JOIN … IS NULL`; correlated `AVG` → `JOIN` to per-show averages |

```bash
mysql -t -u root -p < subquery_tests.sql
```

You should see **29 result rows, every one ending in `PASS`**.

### Testing advanced SQL: `advanced_tests.sql`

All the tests for `advanced_queries.sql` are in this one file. Run it after `seed_data.sql` and **before**
`load_csv.sql` (loading the CSV adds media, which changes the answers); `run_all.sql` already does this.
Statements that must fail are run by a helper procedure that catches the error and checks its number, so
no `--force` is needed.

| # | Shows | Test |
|---|---|---|
| T1 | `INSERT` into a child | A tracks row for a user who does not exist is refused (ERROR 1452), whatever the policy |
| T2 | `UPDATE` of a child's foreign key | Changing a has_tag row to a tag that does not exist is refused (ERROR 1452) |
| T3 | `DELETE` with `ON DELETE CASCADE` | Deleting muskan removes her memberships, friendships, tracks, reviews and, one level further, her review tags |
| T4 | `DELETE` with `ON DELETE RESTRICT` | Deleting grace, a group creator, is refused (ERROR 1451) and none of her other rows change; after the group is handed over, the delete works |
| T5 | `ON UPDATE RESTRICT` | Changing a tag id in use is refused; renaming the tag and deleting a has_tag row are allowed |
| T6 | Three-valued logic | `year < 1950` and `NOT (year < 1950)` together find 10 of 12 items: the 2 NULL years are UNKNOWN in both |
| T7 | Joins on a column with NULLs | Two NULL directors do not join with `=`; they do with `<=>` |
| T8 | `NOT IN` vs `NOT EXISTS` | Over a list containing NULL, `NOT IN` returns nothing, `NOT EXISTS` returns 3 movies, `NOT IN` without the NULLs returns 2 |
| T9 | Outer joins | A condition on the right table in `ON` keeps all 12 items; in `WHERE` it leaves 1 |
| T10 | Aggregates and NULL | `AVG` of 94, 47, 47 and NULL is 62.67 (NULL skipped), not 47 |
| T11 | Nothing changed | Every table is back to its seed row count |

```bash
mysql -t -u root -p < advanced_tests.sql
```

You should see **22 result rows, every one ending in `PASS`**.

### ACID: `add_media.sql`, `add_media_tests.sql`, `log_recovery.sql` and two scripts

The full write-up (what each test shows, the isolation levels, and why REPEATABLE READ is the level we use) is
in `media-tracker/docs/acid.md`.

**Atomicity: `add_media()`.** One call inserts the `media` row, its child row (`books`, `tv_shows`, `movies`,
`podcasts` or `songs`) and its `has_tag` rows in one transaction:

```sql
CALL add_media('movie', 'Tenet', 2020, 'A spy reverses time.', 'Christopher Nolan', NULL, 150, 'mystery, cozy', @id);
```

Any error rolls back all of it and reaches the caller unchanged. `add_media_tests.sql` shows row counts before and
after each call (14 checks, all `PASS`): a good call adds exactly 2 rows (plus one per vibe), and each failing call
(a CHECK on `media`, a CHECK on the child, a missing NOT NULL, a duplicate ISBN, an unknown vibe, an unknown type)
adds 0. It runs with `run_all.sql` and removes its own test rows.

**Isolation: `scripts/isolation_test.sh`.** Two `mysql` sessions at READ COMMITTED and at REPEATABLE READ; it prints
what session A sees at each step and 8 `PASS` checks. Needs `run_all.sql` first. Run `bash scripts/isolation_test.sh`.

**Durability.** Two demos, one of each kind of recovery:
- `log_recovery.sql` (runs with `run_all.sql`): a worked undo/redo example. Four values, a log with 3 transactions, a
  crash with T2 uncommitted; redo what committed, undo what did not. The recovered rows equal the expected rows (`PASS`).
- `scripts/binlog_restore_test.sh`: a mysqldump backup, more committed work, a `DROP DATABASE`, then a restore plus a
  `mysqlbinlog` replay up to just before the drop. Uses a scratch database. Needs the binary log on (the 8.0 default).
  Run `bash scripts/binlog_restore_test.sh`.

### Analysing query algorithms: `load_10k.sql` and `query_algorithms_tests.sql`

The full write-up (a one-page summary of the lecture ideas, the I/O costs worked out by hand, the plan trees and
every measurement) is in `media-tracker/docs/query_algorithms.md`.

These tests need about 10,000 rows, so they run on a larger data set instead of the seed data.
`load_10k.sql` adds 10,000 generated media items, plus users, tags, episodes and 20,000 tracks. It is
not part of `run_all.sql` on purpose, because the other tests check exact row counts on the seed
data. From the `sql` folder, in `mysql`:

```sql
SOURCE run_all.sql;                  -- clean database, all the seed-data tests
SOURCE load_10k.sql;                 -- prints a counts table: every rows value must equal expected
SOURCE query_algorithms_tests.sql;   -- or: mysql -t -u root -p < query_algorithms_tests.sql
```

Run `load_10k.sql` once per build. A second run prints `Duplicate entry 'load_user_001'` and adds
another 10,000 media items that have no child row. If that happens, run `run_all.sql` and load
again; `run_all.sql` is also the way back to the small data.

| # | Shows | Test |
|---|---|---|
| T0 | The 10,000-row data is loaded once | At least 10,000 media rows; media and tracks are 10,007 and 20,003 |
| T1 | Indexes on title, release_year and media_status | EXPLAIN before (`ALL`, every row) and after (`ref` on the index). Each query examines at least 90% fewer rows, takes at least 50% less time and returns the same rows (measured: 98–99.99% fewer rows, 93–99% less time) |
| T2 | Inputs for the B+-tree I/O costs worked out by hand | Each of the 5 trees has 2 levels, as calculated; the cost constants; EXPLAIN for a lookup, a range and an insert; the range examines exactly its 660 matching rows |
| T3 | The three rewrites on the 10k data | Each join returns the same rows as its sub-query; rows read by each |
| T4 | Selection pushdown through a join | Filter after the join, before it, and with pushdown blocked all return the same 400 rows. T4f reports whether before and after give the same plan (they do: MySQL pushes the filter down itself). Blocking the pushdown reads more rows, with and without the index |

You should see **21 result rows ending in `PASS`**, and T4f showing `SAME PLAN`. Times depend on the
machine; the thresholds do not. The file drops and recreates the three indexes, so it ends with them
in place, and it changes no data. It needs `performance_schema` (on by default) and the `RELOAD`
privilege for `FLUSH STATUS`; root has both. 

### Loading the CSV files: `load_csv.sql`

Adds 5 media items (ids 101–105) with their type-specific rows and tags. `LOAD DATA LOCAL INFILE` is off by
default on both the server and the client, so switch it on first. From the `sql` folder:

```bash
mysql --local-infile=1 -u root -p
```
```sql
SET GLOBAL local_infile = 1;
SOURCE load_csv.sql;
```

Run it after `seed_data.sql` (it uses the seed tags). Blank CSV fields become `NULL`, decimals such as `103.5`
load without being rounded, and running it twice does not create duplicates. Workbench instructions
are at the top of the file. If you see *"Loading local data is disabled"*, one of the two switches above is off.

## Design overview

- **18 tables in BCNF (so also 3NF) and 4NF.** People: `users`, `friends`, `user_groups`, `member_of`. Media: `media`, five child
  tables, two episode tables, `tag`, `has_tag`. Activity: `tracks`, `reviews`, `review_tags`, `recommends`.
  The full working (keys, functional dependencies, BCNF, 3NF and 4NF checks) is in `media-tracker/docs/normalisation.md`.
  The FDs reduce to a minimal basis of 28 FDs whose left sides are all declared keys; see `media-tracker/docs/minimal_basis.md`.
- **Inheritance (ISA).** `media` holds what every item has (title, year, summary). `books`,
  `tv_shows`, `movies`, `podcasts` (which have a `host`) and `songs` each hold only their own attributes and share
  `media_id` as primary key and foreign key to `media`. This avoids one wide table that is mostly NULL. Every media item is in exactly
  one child table, so its type is *derived*, not stored: the view `media_with_type` computes it.
- **Weak entity sets.** TV and podcast episodes cannot be identified without their show, so `tv_episodes` has the
  primary key `(media_id, season_number, episode_number)` and `podcast_episodes` has `(media_id, episode_number)`,
  each with `media_id` as a foreign key to its show. Season and episode counts are counted from these rows. A
  review is also a weak entity set: `reviews` is identified by the user who wrote it plus the media item it is
  about, `(user_id, media_id)`.
- **Relationships.** Many-to-many relationships (`friends`, `member_of`, `has_tag`, `tracks`, `reviews`,
  `recommends`) are link tables with composite primary keys. `friends` is a recursive relationship on `users`
  (follower and followed). *Creates* is many-to-one, so it is the column `user_groups.creator_id`.
- **Review tags.** A review can have many tags, which is the many-to-many relationship *Tagged with*, so the tags
  live in `review_tags` instead of repeating the review text once per tag. `normalisation.md` section 2 shows the
  anomalies this avoids, and section 4 shows why independent multi-valued facts sit in separate tables (4NF).
- **Foreign keys** all state their policy explicitly. Rows that only make sense with their parent (track lists,
  memberships, reviews, children of a media item, episodes) are `ON DELETE CASCADE`. A group's creator and a tag
  that is in use are `ON DELETE RESTRICT`, so a user who still owns a group cannot be deleted until the group is
  reassigned or removed. Every key is `ON UPDATE RESTRICT`, because ids never change. The policies are listed in the comment at the top of `schema_users_groups.sql`.
- **Data types.** `INT` ids with `AUTO_INCREMENT`, `VARCHAR` for names, `TEXT` for summaries and reviews, and
  `DECIMAL(5,2)` for durations in decimal minutes (`3.50` means 3 min 30 s, not 3:50). A `NULL` means "unknown"
  (for example a book without an ISBN).
- **Indexes.** MySQL already indexes every primary key, `UNIQUE` column and foreign key. `indexes.sql`
  adds three secondary indexes for the most common filters: `media.title`, `media.release_year` and
  `tracks.media_status`. On the 10k data they cut the rows examined by 98–99.99%; inserts into `media`
  now update three B+-trees instead of one. Evidence: `query_algorithms_tests.sql`.
- **Constraints.** `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE` and `NOT NULL` in the schema files, plus 20 named
  `CHECK` constraints in `checks.sql` (value lists, positive numbers and durations, valid years, simple email and
  ISBN-length rules, no self-follows, no blank text).
- **Naming.** The table is `user_groups` because `GROUPS` is a reserved word in MySQL 8. `password_hash` stores
  a hash, never a plain password; the values in the sample data are fake placeholders.

## Known limitations

- **"One child table per media item" is enforced only in part.** The triggers in `triggers.sql` stop a media item
  from getting a row in a second child table. MySQL cannot declare that every media item *has* a child row, so a
  direct `INSERT INTO media` can still leave one with none. `add_media()` closes that gap for everything added through
  it (media and child row in one transaction). To close it for everyone, give accounts `EXECUTE` on `add_media` and no
  `INSERT` on `media`; `security.sql` does not grant `EXECUTE` yet. `integrity_audit.sql` reports both cases.
- **`add_media()` and ids.** A failed call still uses up an AUTO_INCREMENT id, so `media_id` can have gaps. The vibes
  must already exist in `tag`.
- **Simple validation only.** The email check is a pattern (`x@y.z`, no spaces, one `@`) and the ISBN check only
  tests for 10 or 13 characters.
- **Sample data is illustrative.** Titles are real, but some counts and durations are placeholders.