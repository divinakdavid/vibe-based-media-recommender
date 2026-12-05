# ACID: atomicity, isolation and durability

Each goal below says what was built, what to run, and what the result is. Every result comes from the
committed files; run them after `run_all.sql` (which builds everything and runs the SQL tests).

## 1. Atomicity: `add_media()`

**Problem.** A media item is two rows: one in `media` and one in a child table (`movies`, `books`, ...). Two plain
`INSERT`s can fail half-way (for example the child's CHECK rejects the row) and leave a `media` row with no type.
`triggers.sql` stops a *second* child row but MySQL cannot declare "at least one", so this gap needs a transaction.

**Built.** `add_media.sql`: `CALL add_media(type, title, year, summary, person, isbn, number, vibes, @id)`.
It runs `START TRANSACTION`, inserts the `media` row, then the child row, then one `has_tag` row per vibe, then
`COMMIT`. An `EXIT HANDLER FOR SQLEXCEPTION` rolls back and re-raises the original error, so the caller sees the
real MySQL error and `@id` is `NULL`.

**Done when** (from the plan): a good call adds exactly 2 rows, a failing call changes none.
`add_media_tests.sql` totals the rows in `media`, the five child tables and `has_tag` before and after each call:

| Test | Rows added | Error |
|---|---|---|
| G1-G5 one good call per type, no vibes | 2 | none |
| G6 movie with 2 vibes | 4 (media + child + 2 `has_tag`) | none |
| F1 blank title (CHECK on `media`) | 0 | 3819 |
| F2 movie of 601 minutes (CHECK on the child) | 0 | 3819 |
| F3 ISBN not digits (CHECK on the child) | 0 | 3819 |
| F4 book with no author (NOT NULL) | 0 | 1048 |
| F5 duplicate ISBN (UNIQUE) | 0 | 1062 |
| F6 unknown vibe: `media` and child rows are already inserted | 0 | 1644 |
| F7 second vibe unknown: the first `has_tag` row is already inserted | 0 | 1644 |
| F8 unknown type | 0 | 1644 |

F6 and F7 are the interesting ones: the failure comes *after* rows were written, so they show the rollback working.
Afterwards there are no media items without a child row, and the test removes its rows.

**Limits.** Only items added through `add_media()` are covered; a direct `INSERT INTO media` can still leave an item
with no child (README, Known limitations). A failed call still uses an AUTO_INCREMENT id.

## 2. Isolation: two sessions, two levels

**Built.** `scripts/isolation_test.sh` opens two `mysql` sessions (a SQL file cannot switch session). Session A
reads inside one transaction while session B changes the data, once at READ COMMITTED and once at REPEATABLE READ.

| Step | READ COMMITTED | REPEATABLE READ |
|---|---|---|
| 1 A reads media 3's `release_year` | 2019 | 2019 |
| 2 B changed it, not committed: A reads again (dirty read?) | 2019 | 2019 |
| 3 B committed: A reads again | **1800** (non-repeatable read) | 2019 (same as step 1) |
| 4 B adds an item with `add_media()`: A counts rows (was 7) | **8** (phantom row) | 7 |
| 5 A commits, then reads | 1800, 8 rows | 1800, 8 rows |

Neither level shows uncommitted data (a dirty read would need READ UNCOMMITTED). READ COMMITTED lets A's own
transaction see a different answer to the same question; REPEATABLE READ keeps A on the snapshot from its first
read until it commits. The script checks all of this (8 `PASS`).

**Chosen level: REPEATABLE READ** (MySQL's default, and what the project uses). Reasons:
- Reports and recommendations run several queries in a row (`recommend_media` scores, ranks, then lists). They
  should describe one moment, not a mix of before and after another user's commit.
- `add_media()` is safe at this level: it only inserts rows with a brand-new `media_id`, so no other session can be
  adding a second child row to the same item, and its checks do not depend on rows another session is changing.
- The cost: a long transaction can see data that is slightly old, and writes to the same row wait for each other
  (InnoDB row locks; wait time `innodb_lock_wait_timeout`, 50 s by default). For this app that is acceptable.
  SERIALIZABLE was not needed: no step in the project needs to block other sessions' reads.

## 3. Durability: recovering from a log

Two demonstrations, one for each kind of log.

**a) Undo/redo log, worked by hand: `log_recovery.sql`.** Items A=10, B=20, C=30, D=40. Log (write-ahead, records
`<T, item, old, new>`): T1 sets A 10→15 and commits; T2 sets B 20→25 and C 30→35 and never commits; T3 sets D 40→45
and commits. Crash. On disk: A=10 (T1's change not yet written), B=25 (T2's change written early), C=30, D=40.
Recovery: **redo** forwards what committed (T1, T3: A=15, D=45), then **undo** backwards what did not (T2: C=30, B=20).

| Item | Disk at crash | After recovery | Expected |
|---|---|---|---|
| A | 10 | 15 | 15 |
| B | 25 | 20 | 20 |
| C | 30 | 30 | 30 |
| D | 40 | 45 | 45 |

The procedure `wal_recover()` does the two passes with cursors and the file ends with a `PASS` per item.
(InnoDB does this itself with its redo and undo logs at start-up; this shows the idea on four values.)

**b) Binary-log restore: `scripts/binlog_restore_test.sh`.** A scratch database with 3 rows is backed up with
`mysqldump`. Then 2 inserts and 1 update are committed (only the binary log has them). The expected rows are saved
and the database is dropped. Restoring the backup gives back only the 3 original rows; replaying the binary log
from the backup's position to the position just before the `DROP` (`mysqlbinlog --start-position --stop-position`)
brings back all 5 rows, and the script compares them with the saved rows (`PASS`).

| After | Rows |
|---|---|
| backup restored | 3 (post-backup work missing) |
| binary log replayed to just before the DROP | 5, equal to the saved rows |

## Where the plan's goals are met

| Goal | Evidence |
|---|---|
| `add_media()`: good call = 2 rows, failing call = 0 | `add_media_tests.sql` (14 checks) |
| Isolation at two levels, table of what each session sees, chosen level named with reason | `scripts/isolation_test.sh` and section 2 |
| Undo/redo worked example ends with the expected rows | `log_recovery.sql` |
| Binary-log restore ends with the expected rows | `scripts/binlog_restore_test.sh` |
