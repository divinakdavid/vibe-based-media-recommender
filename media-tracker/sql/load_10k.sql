-- load_10k.sql
-- Adds ~10,000 generated media items (plus users, tags, episodes, tracks) so EXPLAIN has
-- enough rows to show what an index changes. Needs MySQL 8.0.16+.
--
-- HOW TO USE (from media-tracker/sql):
--     mysql -u root -p  ->  SOURCE run_all.sql;     (clean database, all demos)
--                           SOURCE load_10k.sql;    (adds the big data set)
-- NOT part of run_all.sql on purpose: the existing tests check exact row counts on the small
-- seed data. To get the small data back, run run_all.sql again (it drops and rebuilds everything).
-- Run this ONCE per build. A second run stops at the first statement (duplicate username).
--
-- Every generated row is named so it is easy to find: usernames load_user_NNN, titles
-- 'Load Title NNNNN', tags vibe_01 ... vibe_16. Original seed rows (ids 1-7) are untouched.
-- Each media row gets exactly one child row (disjoint and total ISA), so the audit stays at 0.

USE media_tracker;
SET SESSION cte_max_recursion_depth = 25000;

-- 1) 199 users  (first on purpose: a second run fails here and stops)
INSERT INTO users (username, email, password_hash)
WITH RECURSIVE n (i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 199)
SELECT CONCAT('load_user_', LPAD(i, 3, '0')),
       CONCAT('load_user_', LPAD(i, 3, '0'), '@example.com'),
       CONCAT('$2b$12$', REPEAT('x', 25))
FROM n;

-- 2) 10,000 media items. Years 1950-2025, so one year is about 1.3% of the table.
INSERT INTO media (title, release_year, summary)
WITH RECURSIVE n (i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 10000)
SELECT CONCAT('Load Title ', LPAD(i, 5, '0')),
       1950 + (i * 37 % 76),
       CONCAT('Generated item ', i)
FROM n;

-- Lookup tables from item number -> real id (the ids are not assumed to be consecutive)
CREATE TEMPORARY TABLE load_media (i INT PRIMARY KEY, media_id INT NOT NULL);
INSERT INTO load_media
SELECT CAST(SUBSTRING(title, 12) AS UNSIGNED), media_id FROM media WHERE title LIKE 'Load Title %';

CREATE TEMPORARY TABLE load_users (i INT PRIMARY KEY, user_id INT NOT NULL);
INSERT INTO load_users
SELECT CAST(SUBSTRING(username, 11) AS UNSIGNED), user_id FROM users WHERE username LIKE 'load\_user\_%';

-- 3) Exactly one child row per item: item number mod 5 picks the type
INSERT INTO books (media_id, author, isbn, page_count)
SELECT media_id, CONCAT('Author ', i % 500), CONCAT('97800', LPAD(i, 8, '0')), 100 + i % 700
FROM load_media WHERE i % 5 = 0;

INSERT INTO movies (media_id, director, duration_minutes)
SELECT media_id, CONCAT('Director ', i % 300), 80 + i % 90 FROM load_media WHERE i % 5 = 1;

INSERT INTO songs (media_id, artist, duration_minutes)
SELECT media_id, CONCAT('Artist ', i % 400), 2 + i % 7 FROM load_media WHERE i % 5 = 2;

INSERT INTO tv_shows (media_id, director)
SELECT media_id, CONCAT('Director ', i % 300) FROM load_media WHERE i % 5 = 3;

INSERT INTO podcasts (media_id) SELECT media_id FROM load_media WHERE i % 5 = 4;

-- 4) Episodes: 3 per generated TV show, 2 per generated podcast
INSERT INTO tv_episodes (media_id, season_number, episode_number, title, duration_minutes)
SELECT m.media_id, 1, e.k, CONCAT('Episode ', e.k), 30 + (m.i + e.k) % 40
FROM load_media m JOIN (SELECT 1 AS k UNION ALL SELECT 2 UNION ALL SELECT 3) e
WHERE m.i % 5 = 3;

INSERT INTO podcast_episodes (media_id, episode_number, title, duration_minutes)
SELECT m.media_id, e.k, CONCAT('Episode ', e.k), 20 + (m.i + e.k) % 50
FROM load_media m JOIN (SELECT 1 AS k UNION ALL SELECT 2) e
WHERE m.i % 5 = 4;

-- 5) 16 new vibes, and every generated item gets two different ones
INSERT INTO tag (name)
WITH RECURSIVE n (i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 16)
SELECT CONCAT('vibe_', LPAD(i, 2, '0')) FROM n;

INSERT INTO has_tag (media_id, tag_id)
SELECT m.media_id, t.tag_id
FROM load_media m JOIN tag t ON t.name = CONCAT('vibe_', LPAD(1 + m.i % 16, 2, '0'));

INSERT INTO has_tag (media_id, tag_id)
SELECT m.media_id, t.tag_id
FROM load_media m JOIN tag t ON t.name = CONCAT('vibe_', LPAD(1 + (m.i + 5) % 16, 2, '0'));

-- 6) 20,000 tracks. Statuses are skewed on purpose, like real data:
--    50% finished, 25% in_progress, 23% want_to_consume, only 2% dropped.
--    (A filter that keeps 2% of rows is what lets an index examine 90%+ fewer rows.)
--    The (user, item) pairs are all different, so the primary key never collides.
INSERT INTO tracks (user_id, media_id, media_status)
WITH RECURSIVE n (k) AS (SELECT 0 UNION ALL SELECT k + 1 FROM n WHERE k < 19999)
SELECT u.user_id, m.media_id,
       CASE WHEN n.k % 100 < 50 THEN 'finished'
            WHEN n.k % 100 < 75 THEN 'in_progress'
            WHEN n.k % 100 < 98 THEN 'want_to_consume'
            ELSE 'dropped' END
FROM n
JOIN load_users u ON u.i = 1 + n.k % 199
JOIN load_media m ON m.i = 1 + (n.k * 7919) % 10000;

DROP TEMPORARY TABLE load_media;
DROP TEMPORARY TABLE load_users;

-- ---------------- check: expected counts ----------------
SELECT 'media' AS tbl, COUNT(*) AS `rows`, 10007 AS expected FROM media
UNION ALL SELECT 'child rows (must equal media)', (SELECT COUNT(*) FROM books) + (SELECT COUNT(*) FROM movies)
       + (SELECT COUNT(*) FROM songs) + (SELECT COUNT(*) FROM tv_shows) + (SELECT COUNT(*) FROM podcasts), 10007
UNION ALL SELECT 'users', COUNT(*), 202 FROM users
UNION ALL SELECT 'has_tag', COUNT(*), 20014 FROM has_tag
UNION ALL SELECT 'tracks', COUNT(*), 20003 FROM tracks
UNION ALL SELECT 'tv_episodes', COUNT(*), 6003 FROM tv_episodes
UNION ALL SELECT 'podcast_episodes', COUNT(*), 4003 FROM podcast_episodes;