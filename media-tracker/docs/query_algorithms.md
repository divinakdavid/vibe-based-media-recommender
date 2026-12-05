# Analysing query algorithms

**Result:** on the 10,007-item data, the three new indexes cut the rows examined by 98–99.99% and the
time by 93–99%. Every B+-tree has 2 levels, as worked out by hand. The 3 join rewrites return the same
rows as their sub-queries. MySQL pushes a filter below a join by itself: the filter-before and
filter-after versions run the same plan. When that pushdown is blocked, MySQL reads 50 times as many rows.

**Evidence:** `sql/query_algorithms_tests.sql` (21 checks, all `PASS`, on the 10k data) and
`sql/subquery_tests.sql` T10 (4 checks, all `PASS`, on the seed data; `run_all.sql` runs it).

**Measured on** MySQL 26.7.0, with `load_10k.sql` loaded once and the pages in memory. The numbers
below are from one run on a freshly built database. Row counts are the same on every machine; times
are not. EXPLAIN's row estimate for a full scan comes from sampled statistics, so it changes a little
from run to run (we saw 9,784 to 10,122; the true count is 10,007).

To reproduce, from `media-tracker/sql` in `mysql`:

```sql
SOURCE run_all.sql;                  -- builds the database, including indexes.sql
SOURCE load_10k.sql;                 -- adds the 10,000 generated items
SOURCE query_algorithms_tests.sql;   -- 21 PASS rows
```

How things are measured:

| Measure | Meaning |
|---|---|
| rows examined | MySQL's own count (performance_schema, the number the slow query log shows). It leaves out rows read while MySQL fills a temporary table. |
| rows read | Every row the storage engine handed to MySQL (the `Handler_read_*` counters), temporary tables included. Each index lookup or scan ends with one read that finds no more rows, so this is slightly higher than the rows examined. |
| time | The average over 20 to 100 runs of the same prepared statement |
| same rows | The same number of rows and the same checksum (the sum of `CRC32` over every row) |

## 0. The lecture ideas in one page

The sections below apply four ideas from the lectures. This section explains each one simply, using our
tables as the example.

### 0.1 The external memory (EM) model: count the pages

- Data lives on disk in **blocks** (pages). Memory holds only a few of them at a time.
- Moving one block between disk and memory is **one I/O**. Work done in memory is treated as free,
  because one disk read is far slower than many in-memory steps (I/O cost dominates).
- So the cost of an algorithm is **the number of blocks it reads or writes**.

The lecture notation, with our `media` table filled in:

| Symbol | Meaning | `media` | `tracks` |
|---|---|---|---|
| T(R) | number of tuples (rows) in R | 10,007 | 20,003 |
| B(R) | number of blocks R fills | 43 leaves | 64 leaves |
| V(R, x) | number of distinct values of column x | V(media, release_year) ≈ 76 (1950–2025) | V(tracks, media_status) = 4 |

A **table scan** reads every block: B(R) I/Os, so 43 for `media`. That is the baseline every index
has to beat.

### 0.2 B+-trees: a sorted, very wide search tree

- **One node = one block.** A node holds as many keys as fit in a page, so each node has a large
  fan-out M (hundreds of children here, not 2 as in a binary tree).
- **The leaves hold the keys in sorted order** and are linked left to right.
- **Lookup** walks from the root to one leaf: about log_M(N) I/Os. With M in the hundreds, that is
  2 or 3 levels even for large tables. All of our trees have 2 levels.
- **Range search** walks down to the first matching key, then follows the leaf links:
  log_M(N) I/Os plus the leaves that hold the matches.
- **Insert** walks down to a leaf and writes it. A full leaf **splits** in two and adds a key to its
  parent; that can repeat up to the root. Every index on a table is one more tree to update.
- **Clustered vs unclustered.** In a clustered index (InnoDB's primary key) the rows themselves sit in
  key order, so matching rows share pages. In an unclustered (secondary) index the entries are sorted
  but the rows are not, so **each matching row can cost one more I/O**.

### 0.3 Logical query plans: the same answer, different trees

- SQL is translated into a **relational algebra (RA) tree**: tables at the leaves, operators
  (σ, π, ⋈, δ, γ) above them. It is evaluated **bottom-up**.
- A naive translation follows the SQL: FROM becomes joins, then WHERE becomes σ, then SELECT
  becomes π. Sub-queries are planned from the innermost one outwards.
- **Algebraic laws** give equal trees that are cheaper to run:
  - **Push selections down:** σ_C(R ⋈ S) = σ_C(R) ⋈ S when C uses only R's columns. Filtering first
    means fewer rows go into the join.
  - **Commutativity and associativity:** R ⋈ S = S ⋈ R and (R ⋈ S) ⋈ U = R ⋈ (S ⋈ U), so joins can
    be reordered.
  - **Splitting:** σ_{C1 AND C2}(R) = σ_C1(σ_C2(R)), so each part of a condition can be pushed to
    its own table.

### 0.4 Physical query plans: estimate sizes, pick the cheapest

The optimizer cannot run every plan, so it **estimates** how many rows each step produces from
T and V, assuming values are spread evenly:

| Operation | Estimated rows | Our example | Actual |
|---|---|---|---|
| σ x = c (R) | T(R) / V(R, x) | `release_year = 1990`: 10,007 / 76 ≈ 132 | 133 |
| σ x = c (R), x almost unique | T(R) / V(R, x) ≈ 1 | `title = 'Load Title 05000'` | 1 |
| range on x | T(R) × (fraction of values in range) | 1990–1994 is 5 of 76 years: ≈ 658 | 660 |
| R ⋈ S on x | T(R) × T(S) / max(V(R, x), V(S, x)) | tracks ⋈ media: 20,003 × 10,007 / 10,007 = 20,003 | 20,003 |
| σ x = c (R), skewed values | T(R) / V(R, x) | `media_status = 'dropped'`: 20,003 / 4 ≈ 5,000 | 400 |

The last row shows the limit of the even-spread assumption: only 2% of tracks are `dropped`, so
T/V overestimates by more than 12 times. Real optimizers keep histograms for this reason.

- The cheapest plan is the one with the **smallest intermediate results**. Each step then chooses a
  physical operator: a **table scan** or an **index scan** to read a table, a **filter** for σ, and
  a join algorithm (an index-loop join probes an index on the inner table once per outer row).
- **EXPLAIN** shows the plan MySQL picked, with its estimated rows and cost.

### 0.5 What each section tests

| Section | Question | Lecture idea | Short answer |
|---|---|---|---|
| 1 | Do the indexes help? | B+-tree lookup vs table scan | Yes: 98–99.99% fewer rows examined |
| 2 | What do they cost, in I/Os? | EM model, log_M(N), clustered vs unclustered | Lookup 2 I/Os vs 43; range 662 vs 43; insert 6 vs 2 |
| 3 | Is a sub-query slower than a join? | Naive SQL→RA, decorrelation | Only for the correlated one (R3) |
| 4 | Are the rewritten plans equal? | Algebraic laws | Yes, law by law |
| 5 | Does pushing σ below ⋈ matter? | Selection pushdown | 400 rows reach the join instead of 20,003 |

## 1. Indexes on title, release_year and media_status

> **In simple terms.** Without an index, finding one title means reading the whole table (a table
> scan: all 10,007 rows). With a B+-tree on `title`, MySQL walks down the tree straight to the one
> match. The more selective the condition (few matching rows), the bigger the win.

`sql/indexes.sql` creates `idx_media_title`, `idx_media_release_year` and `idx_tracks_media_status`.
`query_algorithms_tests.sql` T1 drops them, runs EXPLAIN and the three queries, creates them again,
and repeats.

| Query | EXPLAIN before | EXPLAIN after | Rows examined | Fewer | Time (ms) | Less time |
|---|---|---|---|---|---|---|
| `media.title = 'Load Title 05000'` | `ALL`, rows ≈ 10,122 | `ref` on `idx_media_title`, rows 1 | 10,007 → 1 | 99.99% | 2.630 → 0.017 | 99.4% |
| `media.release_year = 1990` | `ALL`, rows ≈ 10,122 | `ref` on `idx_media_release_year`, rows 133 | 10,007 → 133 | 98.67% | 2.018 → 0.143 | 92.9% |
| `tracks.media_status = 'dropped'` | `ALL`, rows ≈ 19,923 | `ref` on `idx_tracks_media_status`, rows 400, `Using index` | 20,003 → 400 | 98.00% | 2.806 → 0.201 | 92.9% |

All three meet the targets (at least 90% fewer rows examined and at least 50% less time) and return
the same rows before and after. In EXPLAIN, `ALL` means every row is read; `ref` means MySQL jumps
to the matching index entries.

- **Not measured: `media_status = 'finished'`.** It matches 10,001 of the 20,003 tracks, so even a
  perfect index still examines half the table.
- **`Using index`** means the status index covers the query. Its entries are
  `(media_status, user_id, media_id)`, every column of `tracks`, so MySQL never reads the table itself.
- **Statistics after a bulk load.** Straight after `load_10k.sql`, MySQL's statistics can still
  describe the 7-row seed data. EXPLAIN then guessed 1 row for a full scan of 10,007, and the R3 join
  in section 3 picked a worse plan. The test runs `ANALYZE TABLE` first for that reason.

## 2. B+-tree I/O costs by hand

> **In simple terms.** Using the EM model (section 0.1), we count pages, not rows.
>
> | Operation | With the index | Without it | Why |
> |---|---|---|---|
> | Find one title | 2 I/Os | 43 I/Os | one leaf in the index tree, one leaf in the table |
> | Years 1990–1994 (660 rows) | ≈ 662 I/Os | 43 I/Os | unclustered: roughly one page per matching row |
> | Insert one item | 6 I/Os | 2 I/Os | 3 trees to update instead of 1, read + write each |
>
> The lesson from the lectures: an index is a trade. Lookups get much cheaper, inserts get dearer,
> and an unclustered index only beats a scan when very few rows match.

### 2.1 The model

- **Cost = page I/Os.** One page (block) is 16 KB (`innodb_page_size`). Reading or writing a page
  counts as one I/O.
- **The root of each tree stays in memory**, because every search starts there. Searching a 2-level
  tree therefore costs 1 I/O, the leaf.
- **InnoDB stores each row in a leaf of its primary-key tree** (a clustered index). A secondary index
  leaf holds `(key, primary key)`, so fetching the row means a second search, in the primary-key tree.
  The secondary indexes are therefore *unclustered*: rows that match one key value can sit in any
  leaf of the table.

### 2.2 How big the trees are, by hand and measured

The size of an entry is its column values, plus a 5-byte record header, plus 1 byte for each
variable-length value's length and 1 byte of NULL flags if a column can be NULL. A primary-key leaf
also holds a 6-byte transaction id and a 7-byte rollback pointer. We assume about 16,000 of a
page's 16,384 bytes hold entries.

| Tree | Entry, by hand | Entries per leaf, by hand | Leaves, by hand | Leaves, measured | Entries per leaf, measured |
|---|---|---|---|---|---|
| `media` PRIMARY | 4 id + 16 title + 4 year + 19 summary + 13 hidden + 5 header + 3 = 64 B | 250 | 41 | 43 | 233 |
| `idx_media_title` | 16 title + 1 + 4 media_id + 5 = 26 B | 615 | 17 | 17 | 589 |
| `idx_media_release_year` | 4 year + 1 + 4 media_id + 5 = 14 B | 1,142 | 9 | 9 | 1,112 |
| `tracks` PRIMARY | 4 + 4 + 10.3 status + 1 + 13 hidden + 5 = 37 B | 429 | 47 | 64 | 313 |
| `idx_tracks_media_status` | 10.3 status + 1 + 8 key + 5 = 24 B | 658 | 31 | 31 | 645 |

Notes on the table:

- **Status length.** The average status is 10.3 bytes, from the mix of
  `finished` / `in_progress` / `want_to_consume` / `dropped` (50 / 25 / 23 / 2%).
- **Why `tracks` PRIMARY is off.** `load_10k.sql` inserts tracks in an order unrelated to their key
  `(user_id, media_id)`. Leaves that split in the middle stay part-empty, so the leaves end up about
  73% full (313 of 429 entries). That is typical for a B-tree built from inserts in random key order.
- **Height.** An internal entry is a key, a 4-byte child page number and the header. For `media`
  PRIMARY that is 13 B, so the root can point to about 1,230 leaves. The smallest fan-out here is
  `idx_media_title`, with 30-byte entries and about 530 children. Every tree has far fewer leaves
  than its root can point to (at most 64), so every tree is a root plus leaves: **2 levels**. A
  third level appears only past about 300,000 rows.
- **Measured (T2a).** Each root holds exactly one entry per leaf (43 entries for 43 leaves, and so
  on), so all five trees have 2 levels.

### 2.3 Lookup: `title = 'Load Title 05000'`

**With `idx_media_title`:**

1. Search `idx_media_title`. The root is in memory, so this reads 1 leaf, which gives the media_id.
   That is **1 I/O**.
2. Search `media` PRIMARY for that media_id, reading 1 leaf, which holds the row: **1 I/O**.

Total: **2 I/Os** and 1 row examined. Counting the two roots, it is 4 page visits.

**Without the index:** MySQL reads every leaf of `media` PRIMARY: **43 I/Os** and 10,007 rows
examined.

**Compared with EXPLAIN (T2c), using the cost constants from T2b:**

- **With the index:** `Index lookup ... (cost=0.35 rows=1)`. This is 1 page × 0.25 (a page that
  is already in memory) plus 1 row × 0.1 (CPU). MySQL charges one page for the row it fetches and
  nothing for the index leaf, so EXPLAIN counts 1 page where we count 2.
- **Without the index:** `Table scan on media (cost=1036 rows=10122)`. This is 97 pages × 0.25 plus
  10,122 rows × 0.1. MySQL charges for the 97 pages *allocated* to the table (T2b), not the 43
  leaves in use. Most of the cost, 1,012, is the CPU cost of testing every row, and the index
  removes that part.

### 2.4 Range: `release_year BETWEEN 1990 AND 1994` (660 rows)

**With `idx_media_release_year`:**

1. Search down to the leaf holding the first 1990 entry: **1 I/O**.
2. Read the 660 entries in key order. A leaf holds about 1,112 entries, so they fill one leaf or
   spill into the next: **0 to 1 more I/O**.
3. Fetch each of the 660 rows from `media` PRIMARY, 1 leaf each: **660 I/Os**. The index is
   unclustered: entries are in year order but rows are stored in media_id order, so consecutive
   entries point to different leaves.

Total: **about 662 I/Os** and 660 rows examined. A full scan costs **43 I/Os** and 10,007 rows
examined.

In the pure I/O model the full scan is cheaper here, 43 against 662. An unclustered index wins only
when fewer rows match than the table has leaves, which here is about 43 rows, or 0.4% of the table.
The 660 matching rows are spread over all 43 leaves (about 15 per leaf). Even with every leaf read
only once, the range reads as many pages as a full scan, but it examines 660 rows instead of 10,007.

**Compared with EXPLAIN (T2c):**

- **Plan and cost.** `Index range scan ... (cost=297 rows=660)`. The row count is exact, because
  MySQL counted the entries in the index. 660 × 0.25 = 165 of the cost is one page per row: the same
  660 page reads as step 3. The other 132 is CPU, 0.2 per row.
- **Why MySQL picks the index anyway.** The full scan costs 1,036. MySQL assumes the pages are in
  memory (0.25 a page instead of `io_block_read_cost` = 1), and the per-row CPU cost then decides:
  660 rows cost less than 10,007.
- **Measured (T2d).** 660 rows examined in 0.679 ms, against 10,007 rows in 2.197 ms for the full
  scan.
- **Where MySQL switches (T2c).** MySQL still used the index for 1990–2009 (2,632 rows, 26% of the
  table). For 1980–2009 (about 3,950 rows, 40%) it switched to a full scan. The pure I/O model
  switches at 0.4%.

### 2.5 Insert one media row

`media` is now stored in three trees: PRIMARY, `idx_media_title` and `idx_media_release_year`. In
each tree, the insert searches down to a leaf (the root is in memory), reads it (1 I/O) and writes
it back (1 I/O).

- **Total: 3 trees × 2 = 6 I/Os.** Before the two indexes it was 2 I/Os, so every insert now costs
  about three times as much I/O. That is the price of the 93–99% cheaper lookups. For `tracks`, the
  status index raises an insert from 4 I/Os (PRIMARY and the `media_id` foreign-key index) to 6.
- **A full leaf splits.** That adds 1 write for the new leaf and 1 for its parent, so +2 I/Os.
  PRIMARY grows at its right edge (AUTO_INCREMENT) and splits about once every 233 inserts (its
  entries per leaf). The average stays close to 6: 6 + 2 × (1/233 + 1/589 + 1/1,112) ≈ 6.01 I/Os.
- **Height.** The trees stay at 2 levels until a root fills, at around 300,000 rows.

**Compared with EXPLAIN (T2c):** `Insert into media -> Rows fetched before execution`. With
`FORMAT=TRADITIONAL` it shows `type ALL` and `rows NULL`. EXPLAIN gives no rows and no cost for an
insert: it does not estimate writes at all. The threefold cost of keeping the indexes up to date
never appears in EXPLAIN, so only a calculation like this one, or timing inserts, shows it.

### 2.6 Summary: by hand against EXPLAIN

| Operation | By hand (I/Os, roots in memory) | EXPLAIN rows | EXPLAIN cost | Pages in that cost | Rows examined (measured) |
|---|---|---|---|---|---|
| Lookup by title, index | 2 | 1 | 0.35 = 1 × 0.25 + 0.1 | 1 | 1 |
| Lookup by title, full scan | 43 | ≈ 10,122 | 1,036 = 97 × 0.25 + 1,012 | 97 | 10,007 |
| Lookup `release_year = 1990`, index | 1 + 133 = 134 | 133 | 46.5 = 133 × 0.25 + 13.3 | 133 | 133 |
| Range 1990–1994, index | 1–2 + 660 ≈ 662 | 660 | 297 = 660 × 0.25 + 132 | 660 | 660 |
| Range 1990–1994, full scan | 43 | ≈ 10,122 | 1,036 | 97 | 10,007 |
| Insert one row | 6 (2 before the indexes) | none | none | none | – |

**Where they agree:** for an unclustered index, both count one page per matching row (134 against
133, 662 against 660), and both find that the row fetches, not the index pages, are most of the work.

**Where they differ:**

- MySQL does not charge for the index leaf (1 page against our 2 for a lookup).
- It charges a full scan for all 97 allocated pages, not the 43 in use.
- It prices a page in memory at 0.25 and adds CPU per row. So it prefers the 660-row range (297)
  to the full scan (1,036), while the pure I/O model prefers the full scan (43 against 662).
- It estimates nothing for an insert.

## 3. Three sub-queries rewritten as joins

> **In simple terms.** A sub-query and a join can ask the same question. The difference is how often
> the work is done. A *correlated* sub-query refers to the outer row, so in the naive plan it runs
> once per outer row. R3 computes a show's average episode length 6,003 times (once per episode); the
> join version computes the 2,001 averages once and then matches them up. For R1 and R2, MySQL already
> turns the sub-query into a join, so rewriting by hand gains nothing.

The queries are in `sql/rewrite_queries.sql`.

| Rewrite | Sub-query | Join | Seed answer | 10k answer |
|---|---|---|---|---|
| R1 | `IN`, three levels deep (media with a vibe muskan used) | `JOIN` + `DISTINCT` | 5 items | 5 items |
| R2 | `NOT EXISTS` (users with no review) | `LEFT JOIN ... WHERE r.user_id IS NULL` | divina, grace | 201 users |
| R3 | correlated `AVG` (episodes longer than their show's average) | `JOIN` to `GROUP BY media_id` averages | Pilot | 2,001 episodes |

Each join returns exactly the same rows as its sub-query: `subquery_tests.sql` T10 checks this row for row
on the seed data, and `query_algorithms_tests.sql` T3 checks it on the 10k data.

**Why each rewrite is equivalent:**

- **R1.** `IN` keeps an item once, however many tags match; the join returns it once per matching
  tag (8 rows on the seed data instead of 5, as `subquery_tests.sql` T10b shows). `DISTINCT` removes
  the copies. That is safe because media_id, the key of `media`, is in the SELECT list. On the title
  alone, DISTINCT would merge two different items with the same name.
- **R2.** The `LEFT JOIN` pads a user who has no review with NULLs. `r.user_id` is part of the key
  of `reviews`, so it is NULL only in those padded rows.
- **R3.** The derived table works out each show's average once instead of once per episode, and the
  join hands each episode its own show's average.

What MySQL does with each version (EXPLAIN in T3, on the 10k data):

| Rewrite | Sub-query plan | Join plan | Rows read (sub / join) | Time, ms (sub / join) |
|---|---|---|---|---|
| R1 | semi-join: `Materialize with deduplication` of the matching media_ids, then a primary-key lookup in `media` | `rt ⋈ h ⋈ m`, then `Temporary table with deduplication` | 25 / 34 | 0.033 / 0.035 |
| R2 | `Nested loop antijoin` | also `Nested loop antijoin`: MySQL recognises `LEFT JOIN ... IS NULL` | 409 / 406 | 0.096 / 0.127 |
| R3 | `dependent` sub-query: the average is recomputed for each of the 6,003 episodes | `Group aggregate` once (2,001 averages), then a join | 30,018 / 16,011 | 10.075 / 7.509 |

- **R1 and R2: no gain.** MySQL already turns these sub-queries into a semi-join and an anti-join, so
  both versions cost about the same.
- **R3: the rewrite matters.** The join reads 47% fewer rows. Its time was 7.5 ms in this first run
  after the load and about 4.8 ms in later runs, against about 10 ms for the sub-query.
- **MySQL can do R3's rewrite itself,** but only with `SET optimizer_switch = 'subquery_to_derived=on'`,
  which is off by default. With it on, EXPLAIN shows the same grouped derived table and join.

## 4. Equivalent logical plans

> **In simple terms.** Each query is drawn as an RA tree, read from the leaves (tables) up to the
> root (the answer). Two trees are equal if one can be turned into the other with the algebraic laws
> from section 0.3. The usual moves are: push σ down towards the tables, reorder the joins, and
> remove duplicates (δ) early when that cannot change the answer.

Notation: σ selection, π projection, ⋈ join, ⋉ semi-join (keep left rows that have a match),
▷ anti-join (keep left rows that have none), ⟕ left outer join, δ duplicate elimination, γ grouping,
− difference. Read each tree bottom-up: the leaves are tables.

Rewrite laws used:

- **(a)** σ_c(R ⋈ S) = σ_c(R) ⋈ S when c uses only R's columns (selection pushdown).
- **(b)** ⋈ is commutative and associative, so joins can be reordered.
- **(c)** R ⋉ S = π_R(R ⋈ δ(π_k S)), where k is the join column: joining with a duplicate-free
  list of keys keeps each R row once.
- **(d)** σ_c(R ⋈ S) = R ⋈_c S (a selection after a join is a θ-join).
- **(e)** R ▷ S = R − π_R(R ⋈ S).

### R1: `IN` and `JOIN + DISTINCT`

**R1-1, the sub-query as written.** Each `IN` is a semi-join, evaluated from the inside out.

```
π m.media_id, m.title
└── ⋉  m.media_id = h.media_id
    ├── media m
    └── ⋉  h.tag_id = rt.tag_id
        ├── has_tag h
        └── ⋉  rt.user_id = u.user_id
            ├── review_tags rt
            └── σ u.username = 'muskan'
                └── users u
```

**R1-2, the join as written.** Join everything, then select, project and remove duplicates.

```
δ
└── π m.media_id, m.title
    └── σ u.username = 'muskan'
        └── ⋈  h.media_id = m.media_id
            ├── ⋈  rt.tag_id = h.tag_id
            │   ├── ⋈  u.user_id = rt.user_id
            │   │   ├── users u
            │   │   └── review_tags rt
            │   └── has_tag h
            └── media m
```

**R1-3: R1-2 with the selection pushed down to `users` (law a).** This is the order MySQL runs the
join version: one user, their 2 review tags, the items with those tags, then those items.

```
δ
└── π m.media_id, m.title
    └── ⋈  h.media_id = m.media_id
        ├── ⋈  rt.tag_id = h.tag_id
        │   ├── ⋈  u.user_id = rt.user_id
        │   │   ├── σ u.username = 'muskan'
        │   │   │   └── users u
        │   │   └── review_tags rt
        │   └── has_tag h
        └── media m
```

**R1-4, MySQL's plan for the sub-query (law c).** The duplicate media_ids are removed *before* the
last join (`Materialize with deduplication`), so each item is fetched once.

```
π m.media_id, m.title
└── ⋈  m.media_id = h.media_id
    ├── media m
    └── δ
        └── π h.media_id
            └── ⋈  rt.tag_id = h.tag_id
                ├── ⋈  u.user_id = rt.user_id
                │   ├── σ u.username = 'muskan'
                │   │   └── users u
                │   └── review_tags rt
                └── has_tag h
```

**Why they are equivalent:**

- **R1-1 = R1-4** by law (c), applied to each semi-join.
- **R1-4 = R1-3:** moving δ from below the last join to the top gives the same rows, because media_id
  is the key of `media`. The copies the join makes are exact duplicates, and δ at the top removes
  exactly those.
- **R1-3 = R1-2** by law (a), and laws (b) for the join order.

### R2: `NOT EXISTS` and `LEFT JOIN ... IS NULL`

**R2-1, the sub-query: an anti-join.**

```
π u.user_id, u.username
└── ▷  u.user_id = r.user_id
    ├── users u
    └── reviews r
```

**R2-2, the join rewrite.**

```
π u.user_id, u.username
└── σ r.user_id IS NULL
    └── ⟕  u.user_id = r.user_id
        ├── users u
        └── reviews r
```

**R2-3, as a set difference (law e): all users minus those who have a review.**

```
−
├── π u.user_id, u.username
│   └── users u
└── π u.user_id, u.username
    └── ⋈  u.user_id = r.user_id
        ├── users u
        └── reviews r
```

**R2-4, MySQL's plan for `NOT EXISTS`:** an anti-join against a duplicate-free list of reviewers
(`Materialize with deduplication`).

```
π u.user_id, u.username
└── ▷  u.user_id = r.user_id
    ├── users u
    └── δ
        └── π r.user_id
            └── reviews r
```

**Why they are equivalent:**

- **R2-1 = R2-3** by law (e).
- **R2-1 = R2-2:** the outer join keeps every user, and the users with no review get a padded row
  where every column of `reviews` is NULL. `r.user_id` is a key column, never NULL in a real review,
  so `σ IS NULL` keeps exactly those padded rows.
- **R2-1 = R2-4:** whether a user has a partner depends only on `r.user_id`, so projecting `reviews`
  to that column and removing duplicates changes nothing.
- MySQL runs R2-2 as an anti-join too (`Nested loop antijoin` in T3).

### R3: correlated `AVG` and `JOIN` to grouped averages

Let A = γ media_id; AVG(duration_minutes) → avg_minutes (tv_episodes), the average of each show.

The correlated sub-query as written has no plain relational-algebra tree. It runs once per outer row,
and EXPLAIN calls it `dependent`. Rewriting it as a join with A is called *decorrelation*; R3-1 is
the result.

**R3-1, the join as written: join, then select.**

```
π e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
└── σ e.duration_minutes > a.avg_minutes
    └── ⋈  e.media_id = a.media_id
        ├── tv_episodes e
        └── γ media_id; AVG(duration_minutes) → avg_minutes        (= a)
            └── tv_episodes
```

**R3-2: the selection folded into the join condition (law d), only the two columns γ needs kept below
it, and the join order MySQL uses: the 2,001 averages first, then each show's episodes by primary key.**

```
π e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
└── ⋈  a.media_id = e.media_id ∧ e.duration_minutes > a.avg_minutes
    ├── γ media_id; AVG(duration_minutes) → avg_minutes            (= a)
    │   └── π media_id, duration_minutes
    │       └── tv_episodes
    └── tv_episodes e
```

**Why they are equivalent:**

- **The condition:** law (d) turns the selection into part of the join condition.
- **The projection below γ:** γ uses only media_id and duration_minutes, so dropping the other
  columns first changes nothing.
- **The join order:** law (b).
- **The sub-query:** the correlated version computes the same AVG for each episode's media_id, but
  6,003 times instead of 2,001.

## 5. Selection pushdown through a join

> **In simple terms.** "Filter, then join" beats "join, then filter", because the join gets fewer
> rows. The size estimate from section 0.4 says tracks ⋈ media makes 20,003 rows; filtering on
> `dropped` first leaves only 400 to join. The finding: MySQL already makes this move by itself, so
> where you write the filter in SQL does not matter. Only when we block it with hints does the cost
> jump, to 50 times as many rows read.

Question: who dropped which item? `σ media_status = 'dropped' (tracks ⋈ media)`, 400 rows.

**Filter after the join (version A, as the SQL is written):**

```
π t.user_id, m.media_id, m.title
└── σ t.media_status = 'dropped'
    └── ⋈  t.media_id = m.media_id
        ├── tracks t                  20,003 rows
        └── media m
```

**Filter before the join (version B, a derived table):**

```
π t.user_id, m.media_id, m.title
└── ⋈  t.media_id = m.media_id
    ├── σ media_status = 'dropped'    400 rows
    │   └── tracks t
    └── media m
```

The two are equal by law (a), because the condition uses only columns of `tracks`. Without pushdown,
20,003 joined rows reach the filter; with it, only 400 tracks reach the join.

Measured (T4):

| Version | What EXPLAIN shows | Rows examined | Rows read | Time (ms) | Same rows as A |
|---|---|---|---|---|---|
| A filter after the join | index lookup on `idx_tracks_media_status` (400), then a primary-key lookup in `media` for each | 800 | 801 | 0.456 | yes |
| B filter before the join | **the same plan as A** | 800 | 801 | 0.462 | yes |
| C after the join, pushdown blocked | scan all 10,122 (est.) media, look up their tracks (20,003), materialise the whole join, then look up 'dropped' in it | 400 * | 40,420 | 27.711 | yes |
| D as A, without the status index | table scan of `tracks` (20,003) with the filter, then 400 lookups | 20,403 | 20,406 | 3.177 | yes |
| E as B, without the status index | the same plan as D | 20,403 | 20,406 | 3.172 | yes |

\* MySQL's rows-examined counter leaves out the 30,010 rows (10,007 + 20,003) read to build the
temporary table, so it shows only the 400 read back from it. The rows-read column counts them all.
C blocks the pushdown with the hints `NO_MERGE(j)`, which keeps the join as a temporary table, and
`NO_DERIVED_CONDITION_PUSHDOWN(j)`, which keeps the WHERE outside it.

**Finding.** Writing the filter before the join (B) gives exactly the same plan, and the same 800
rows examined, as writing it after (A). MySQL's optimizer merges the derived table and applies the
condition while it reads `tracks`, so it pushes the selection below the join by itself. The same
holds without the index (D and E). Blocked from doing that (C), MySQL builds the full 20,003-row join
first: it reads 40,420 rows instead of 801 and takes 60 times as long (27.7 ms against 0.46 ms),
so here pushdown saves 98.0% of the rows read. Without the index,
pushdown alone still halves the rows read: 20,406 instead of 40,420, because only 400 of the 20,003
tracks reach the join.

## 6. Files

| File | What it does |
|---|---|
| `sql/indexes.sql` | Creates the three indexes. `run_all.sql` runs it after `checks.sql`. |
| `sql/rewrite_queries.sql` | The three sub-queries and their join versions, with the expected seed answers |
| `sql/subquery_tests.sql` | T10a–T10d check the rewrites on the seed data; `run_all.sql` runs it |
| `sql/query_algorithms_tests.sql` | T0–T4 on the 10k data: 21 `PASS` rows, plus one finding row (T4f) |
