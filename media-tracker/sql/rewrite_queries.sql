-- rewrite_queries.sql
-- Three sub-queries from subquery_queries.sql, each rewritten as a join that returns the same rows.
--
--   R1  IN, three levels deep (1a)           a semi-join     ->  JOIN + DISTINCT
--   R2  NOT EXISTS (2b)                      an anti-join    ->  LEFT JOIN ... IS NULL
--   R3  correlated sub-query with AVG (5a)   per-row average ->  JOIN to a grouped derived table
--
-- Each section gives the sub-query, the join, why they are equivalent, and the result expected
-- from seed_data.sql. query_algorithms_tests.sql T3 shows what EXPLAIN says MySQL does with each
-- version on the 10,000-row data.
--
-- Everything here is a SELECT, so the data is unchanged and the file can be run any number of
-- times. Run it after seed_data.sql and BEFORE load_csv.sql (that script adds more media, which
-- changes the answers). subquery_tests.sql T10 checks every pair on the seed data, and
-- query_algorithms_tests.sql checks them again on the 10,000-row data.

USE media_tracker;

-- =====================================================================
-- R1) IN (a semi-join)  ->  JOIN + DISTINCT
--     Question: Which media items carry a vibe that muskan used when tagging one of her reviews?
-- =====================================================================

-- R1a) Sub-query version (subquery_queries.sql 1a).
--      IN keeps a media row once if AT LEAST ONE matching row exists, however many there are.
-- Expected:   5 rows: The Secret History (1), Twin Peaks (2), Moonlight Sonata (5),
--             Dead Poets Society (6), Clair de Lune (7)
SELECT m.media_id, m.title
FROM media AS m
WHERE m.media_id IN (SELECT h.media_id
                     FROM has_tag AS h
                     WHERE h.tag_id IN (SELECT rt.tag_id
                                        FROM review_tags AS rt
                                        WHERE rt.user_id = (SELECT u.user_id
                                                            FROM users AS u
                                                            WHERE u.username = 'muskan')))
ORDER BY m.media_id;

-- R1b) Join version.
--      A join returns one row per matching (item, tag) pair, so an item that has BOTH of muskan's
--      tags (dark academia and melancholy) would appear twice. DISTINCT removes the copies.
--      Why this is safe: the SELECT list contains media_id, the key of media, so DISTINCT never
--      merges two different items. If we selected only the title, DISTINCT would merge two
--      different items with the same title (a book and its film), and the sub-query would not.
-- Expected:   the same 5 rows as R1a
SELECT DISTINCT m.media_id, m.title
FROM users AS u
JOIN review_tags AS rt ON rt.user_id = u.user_id
JOIN has_tag     AS h  ON h.tag_id   = rt.tag_id
JOIN media       AS m  ON m.media_id = h.media_id
WHERE u.username = 'muskan'
ORDER BY m.media_id;

-- R1c) The same join WITHOUT DISTINCT, to show why it is needed.
-- Expected:   8 rows: The Secret History, Moonlight Sonata and Dead Poets Society appear twice
--             (they carry both tags), Twin Peaks and Clair de Lune once
SELECT m.media_id, m.title, rt.tag_id
FROM users AS u
JOIN review_tags AS rt ON rt.user_id = u.user_id
JOIN has_tag     AS h  ON h.tag_id   = rt.tag_id
JOIN media       AS m  ON m.media_id = h.media_id
WHERE u.username = 'muskan'
ORDER BY m.media_id, rt.tag_id;

-- =====================================================================
-- R2) NOT EXISTS (an anti-join)  ->  LEFT JOIN ... IS NULL
--     Question: Which users have never written a review?
--     (subquery_tests.sql T2e already shows this rewrite for 2a, media nobody tracks.)
-- =====================================================================

-- R2a) Sub-query version (subquery_queries.sql 2b).
-- Expected:   2 rows: divina (2), grace (3)
SELECT u.user_id, u.username
FROM users AS u
WHERE NOT EXISTS (SELECT 1
                  FROM reviews AS r
                  WHERE r.user_id = u.user_id)
ORDER BY u.user_id;

-- R2b) Join version.
--      The LEFT JOIN keeps every user. A user with no review is paired with a row of NULLs, so
--      r.user_id IS NULL keeps exactly those users.
--      Why this is safe: r.user_id is part of the primary key of reviews, so it is never NULL in
--      a real review row. The test must use such a column: on a nullable column, a real row whose
--      value happens to be NULL would be kept too.
--      No DISTINCT is needed: a user with reviews can match many rows, but all of them fail the
--      IS NULL test, and a user without reviews has exactly one (padded) row.
-- Expected:   the same 2 rows as R2a
SELECT u.user_id, u.username
FROM users AS u
LEFT JOIN reviews AS r ON r.user_id = u.user_id
WHERE r.user_id IS NULL
ORDER BY u.user_id;

-- =====================================================================
-- R3) Correlated sub-query with AVG  ->  JOIN to a grouped derived table ("decorrelation")
--     Question: Which TV episodes are longer than the average episode of THEIR OWN show?
-- =====================================================================

-- R3a) Sub-query version (subquery_queries.sql 5a).
--      The inner query uses e.media_id, so it is evaluated again for every episode: a show with
--      3 episodes has its average computed 3 times.
-- Expected:   1 row: Twin Peaks (2), season 1, episode 1, "Pilot", 94.00
--             (the average of 94, 47 and 47 is 62.67)
SELECT e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
FROM tv_episodes AS e
WHERE e.duration_minutes > (SELECT AVG(e2.duration_minutes)
                            FROM tv_episodes AS e2
                            WHERE e2.media_id = e.media_id)
ORDER BY e.media_id, e.season_number, e.episode_number;

-- R3b) Join version.
--      The derived table computes each show's average ONCE (GROUP BY media_id), and the join on
--      media_id hands every episode its own show's average.
--      Why this is safe: the averages are grouped from the same table, so every episode's show has
--      a row in a, and the inner join drops no episode. AVG skips NULL durations in both versions,
--      and a NULL duration fails the > test in both.
--      MySQL makes this rewrite itself only when optimizer_switch 'subquery_to_derived' is on, and
--      it is off by default.
-- Expected:   the same row as R3a
SELECT e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
FROM tv_episodes AS e
JOIN (SELECT media_id, AVG(duration_minutes) AS avg_minutes
      FROM tv_episodes
      GROUP BY media_id) AS a ON a.media_id = e.media_id
WHERE e.duration_minutes > a.avg_minutes
ORDER BY e.media_id, e.season_number, e.episode_number;
