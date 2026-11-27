-- query_algorithms_tests.sql
-- Tests for indexes, EXPLAIN, B+-tree costs, sub-query rewrites and selection pushdown.
--
-- Needs the 10,000-row data. From the sql folder, in mysql:
--     SOURCE run_all.sql;  SOURCE load_10k.sql;  SOURCE query_algorithms_tests.sql;
--
--   T0  The 10,000-row data is loaded
--   T1  The three indexes: EXPLAIN and timings before and after. Each query must examine at
--       least 90% fewer rows and take at least 50% less time
--   T2  Numbers for the B+-tree cost calculations: tree sizes, and EXPLAIN for a lookup, a range
--       and an insert
--   T3  The three join rewrites return the same rows as their sub-queries
--   T4  Filtering before a join versus after it
--
-- "rows examined" is MySQL's own count. It misses rows that go into a temporary table, so T3 and
-- T4 also show "rows read", which counts those too.
--
-- The file drops and recreates the indexes but changes no data, so it can be run again.
-- It needs root (for FLUSH STATUS). Times differ between machines; the pass marks do not.

USE media_tracker;

-- =====================================================================
-- Helpers
-- =====================================================================
DROP TEMPORARY TABLE IF EXISTS qa_results;
CREATE TEMPORARY TABLE qa_results (
    name           VARCHAR(60),
    phase          VARCHAR(60),
    rows_examined  BIGINT,
    rows_read      BIGINT,
    full_scan      TINYINT,          -- 1 if MySQL read a table without using any index
    avg_ms         DECIMAL(12,4),
    result_rows    BIGINT,
    checksum       BIGINT,
    PRIMARY KEY (name, phase)
);

DROP PROCEDURE IF EXISTS qa_measure;
DROP PROCEDURE IF EXISTS qa_explain;
DROP PROCEDURE IF EXISTS qa_drop_index;

DELIMITER //

-- Runs p_query once to count its rows, then p_reps more times to time it, and stores the numbers
-- in qa_results. p_cols lists the query's columns (as q.column) for the checksum.
-- Nothing may examine rows between FLUSH STATUS and EXECUTE: inside a procedure MySQL would add
-- them to the next statement's count.
CREATE PROCEDURE qa_measure(IN p_name VARCHAR(60), IN p_phase VARCHAR(60), IN p_query TEXT,
                            IN p_cols TEXT, IN p_reps INT)
BEGIN
    DECLARE i INT DEFAULT 0;
    SET @qa_sql = CONCAT('SELECT COUNT(*), SUM(CRC32(CONCAT_WS(''|'', ', p_cols, '))) ',
                         'INTO @qa_rows, @qa_checksum FROM (', p_query, ') AS q');

    PREPARE qa_once FROM @qa_sql;
    FLUSH STATUS;
    EXECUTE qa_once;
    SELECT SUM(VARIABLE_VALUE) INTO @qa_rows_read
    FROM performance_schema.session_status
    WHERE VARIABLE_NAME LIKE 'Handler\_read\_%';
    SELECT SUM_ROWS_EXAMINED, SUM_NO_INDEX_USED INTO @qa_examined, @qa_no_index
    FROM performance_schema.prepared_statements_instances
    WHERE OWNER_THREAD_ID = PS_CURRENT_THREAD_ID() AND STATEMENT_NAME = 'qa_once';
    DEALLOCATE PREPARE qa_once;

    PREPARE qa_timed FROM @qa_sql;
    WHILE i < p_reps DO
        EXECUTE qa_timed;
        SET i = i + 1;
    END WHILE;
    SELECT SUM_TIMER_EXECUTE / COUNT_EXECUTE / 1000000000 INTO @qa_ms   -- picoseconds -> ms
    FROM performance_schema.prepared_statements_instances
    WHERE OWNER_THREAD_ID = PS_CURRENT_THREAD_ID() AND STATEMENT_NAME = 'qa_timed';
    DEALLOCATE PREPARE qa_timed;

    REPLACE INTO qa_results
    VALUES (p_name, p_phase, @qa_examined, @qa_rows_read, @qa_no_index > 0, @qa_ms,
            @qa_rows, @qa_checksum);
END//

-- Prints a label, then the plan of p_query in the given EXPLAIN format (TRADITIONAL or TREE)
CREATE PROCEDURE qa_explain(IN p_label VARCHAR(100), IN p_format VARCHAR(12), IN p_query TEXT)
BEGIN
    SELECT p_label AS explain_for;
    SET @qa_explain_sql = CONCAT('EXPLAIN FORMAT=', p_format, ' ', p_query);
    PREPARE qa_e FROM @qa_explain_sql;
    EXECUTE qa_e;
    DEALLOCATE PREPARE qa_e;
END//

CREATE PROCEDURE qa_drop_index(IN p_table VARCHAR(64), IN p_index VARCHAR(64))
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.STATISTICS
               WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = p_table AND INDEX_NAME = p_index) THEN
        SET @qa_ddl = CONCAT('ALTER TABLE ', p_table, ' DROP INDEX ', p_index);
        PREPARE qa_d FROM @qa_ddl;
        EXECUTE qa_d;
        DEALLOCATE PREPARE qa_d;
    END IF;
END//

DELIMITER ;

-- =====================================================================
-- T0  The 10,000-row data is loaded
-- =====================================================================
SET @media = (SELECT COUNT(*) FROM media), @tracks = (SELECT COUNT(*) FROM tracks);
SELECT 'T0a at least 10,000 media rows (else run load_10k.sql)' AS test, '>= 10000' AS expected,
       @media AS actual, IF(@media >= 10000, 'PASS', 'FAIL') AS result;
SELECT 'T0b loaded once: media:tracks as expected' AS test, '10007:20003' AS expected,
       CONCAT(@media, ':', @tracks) AS actual,
       IF(@media = 10007 AND @tracks = 20003, 'PASS', 'FAIL') AS result;

-- Fresh statistics. Right after load_10k.sql they can still describe the 7-row seed data: EXPLAIN
-- then guesses 1 row for a full scan of 10,007, and the optimizer can pick a worse plan.
ANALYZE TABLE media, tracks, tv_episodes, users, reviews, review_tags, has_tag;

-- =====================================================================
-- T1  Indexes: EXPLAIN and measurements before and after
--     media_status = 'finished' is not used: it matches half of tracks, so no index can make
--     MySQL examine 90% fewer rows for it.
-- =====================================================================
SET @q_title  = 'SELECT * FROM media WHERE title = ''Load Title 05000''';
SET @q_year   = 'SELECT * FROM media WHERE release_year = 1990';
SET @q_status = 'SELECT * FROM tracks WHERE media_status = ''dropped''';
SET @cols_media  = 'q.media_id, q.title, q.release_year, q.summary';
SET @cols_tracks = 'q.user_id, q.media_id, q.media_status';

-- Before: none of the three indexes exists
CALL qa_drop_index('media',  'idx_media_title');
CALL qa_drop_index('media',  'idx_media_release_year');
CALL qa_drop_index('tracks', 'idx_tracks_media_status');

CALL qa_explain('T1 BEFORE  title = ''Load Title 05000''  (expect type ALL: every row)', 'TRADITIONAL', @q_title);
CALL qa_explain('T1 BEFORE  release_year = 1990', 'TRADITIONAL', @q_year);
CALL qa_explain('T1 BEFORE  media_status = ''dropped''', 'TRADITIONAL', @q_status);

CALL qa_measure('T1a title lookup',        'before', @q_title,  @cols_media,  100);
CALL qa_measure('T1b release_year = 1990', 'before', @q_year,   @cols_media,  100);
CALL qa_measure('T1c status = dropped',    'before', @q_status, @cols_tracks, 100);

-- After: the same three indexes as indexes.sql
CREATE INDEX idx_media_title         ON media  (title);
CREATE INDEX idx_media_release_year  ON media  (release_year);
CREATE INDEX idx_tracks_media_status ON tracks (media_status);
ANALYZE TABLE media, tracks;        -- fresh statistics, including the leaf-page counts used in T2

CALL qa_explain('T1 AFTER  title = ''Load Title 05000''  (expect type ref on idx_media_title)', 'TRADITIONAL', @q_title);
CALL qa_explain('T1 AFTER  release_year = 1990', 'TRADITIONAL', @q_year);
CALL qa_explain('T1 AFTER  media_status = ''dropped''', 'TRADITIONAL', @q_status);

CALL qa_measure('T1a title lookup',        'after', @q_title,  @cols_media,  100);
CALL qa_measure('T1b release_year = 1990', 'after', @q_year,   @cols_media,  100);
CALL qa_measure('T1c status = dropped',    'after', @q_status, @cols_tracks, 100);

-- (A TEMPORARY table can be read only once per query in MySQL, so the before and after rows are
--  put side by side with MAX(IF(...)) instead of a self-join.)
SELECT x.name AS test,
       x.rows_before, x.rows_after,
       ROUND(100 * (x.rows_before - x.rows_after) / x.rows_before, 2) AS pct_fewer_rows,
       ROUND(x.ms_before, 3) AS ms_before, ROUND(x.ms_after, 3) AS ms_after,
       ROUND(100 * (x.ms_before - x.ms_after) / x.ms_before, 1) AS pct_less_time,
       CONCAT(IF(x.scan_before, 'full scan', 'index'), ' -> ', IF(x.scan_after, 'full scan', 'index')) AS plan,
       IF(x.n_before = x.n_after AND x.sum_before = x.sum_after,
          CONCAT('yes (', x.n_after, ')'), 'NO') AS same_rows,
       IF(x.scan_before = 1 AND x.scan_after = 0
          AND x.rows_before - x.rows_after >= 0.9 * x.rows_before
          AND x.ms_before - x.ms_after >= 0.5 * x.ms_before
          AND x.n_before = x.n_after AND x.sum_before = x.sum_after,
          'PASS', 'FAIL') AS result
FROM (SELECT name,
             MAX(IF(phase = 'before', rows_examined, NULL)) AS rows_before,
             MAX(IF(phase = 'after',  rows_examined, NULL)) AS rows_after,
             MAX(IF(phase = 'before', avg_ms,        NULL)) AS ms_before,
             MAX(IF(phase = 'after',  avg_ms,        NULL)) AS ms_after,
             MAX(IF(phase = 'before', full_scan,     NULL)) AS scan_before,
             MAX(IF(phase = 'after',  full_scan,     NULL)) AS scan_after,
             MAX(IF(phase = 'before', result_rows,   NULL)) AS n_before,
             MAX(IF(phase = 'after',  result_rows,   NULL)) AS n_after,
             MAX(IF(phase = 'before', checksum,      NULL)) AS sum_before,
             MAX(IF(phase = 'after',  checksum,      NULL)) AS sum_after
      FROM qa_results
      WHERE name LIKE 'T1%'
      GROUP BY name) AS x
ORDER BY x.name;

-- =====================================================================
-- T2  B+-tree inputs and EXPLAIN for the hand calculations of lookup, range and insert costs
-- =====================================================================

-- T2a  Entries, leaf pages and levels of each tree.
--      Levels: when the root holds one entry per leaf page, the root points straight at the
--      leaves, so the tree has 2 levels (root + leaves), as worked out by hand.
--      INNODB_BUFFER_PAGE only lists pages that are in memory, so each tree is used once first.
DO (SELECT COUNT(*) FROM media  FORCE INDEX (PRIMARY)                 WHERE media_id = 1),
   (SELECT COUNT(*) FROM media  FORCE INDEX (idx_media_title)         WHERE title = 'x'),
   (SELECT COUNT(*) FROM media  FORCE INDEX (idx_media_release_year)  WHERE release_year = 1990),
   (SELECT COUNT(*) FROM tracks FORCE INDEX (PRIMARY)                 WHERE user_id = 1),
   (SELECT COUNT(*) FROM tracks FORCE INDEX (idx_tracks_media_status) WHERE media_status = 'dropped');

SELECT CONCAT('T2a ', s.table_name, '.', s.index_name) AS test,
       c.entries,
       s.stat_value AS leaf_pages,
       ROUND(c.entries / s.stat_value) AS entries_per_leaf,
       bp.NUMBER_RECORDS AS root_entries,
       CASE WHEN bp.NUMBER_RECORDS IS NULL THEN 'root not in memory: run again'
            WHEN bp.NUMBER_RECORDS = s.stat_value THEN '2'
            ELSE '3 or more' END AS levels,
       '2' AS levels_by_hand,
       IF(bp.NUMBER_RECORDS = s.stat_value, 'PASS', 'FAIL') AS result
FROM mysql.innodb_index_stats AS s
JOIN (SELECT 'media' AS tbl, COUNT(*) AS entries FROM media
      UNION ALL
      SELECT 'tracks', COUNT(*) FROM tracks) AS c ON c.tbl = s.table_name
JOIN information_schema.INNODB_TABLES  AS it ON it.NAME = CONCAT('media_tracker/', s.table_name)
JOIN information_schema.INNODB_INDEXES AS ii ON ii.TABLE_ID = it.TABLE_ID AND ii.NAME = s.index_name
LEFT JOIN information_schema.INNODB_BUFFER_PAGE AS bp
       ON bp.SPACE = ii.SPACE AND bp.PAGE_NUMBER = ii.PAGE_NO
WHERE s.database_name = 'media_tracker'
  AND s.stat_name = 'n_leaf_pages'
  AND (s.table_name, s.index_name) IN (('media', 'PRIMARY'), ('media', 'idx_media_title'),
                                       ('media', 'idx_media_release_year'),
                                       ('tracks', 'PRIMARY'), ('tracks', 'idx_tracks_media_status'))
ORDER BY s.table_name, s.index_name = 'PRIMARY' DESC, s.index_name;

-- T2b  What EXPLAIN's cost is made of: the cost constants, and the pages MySQL charges for a
--      full scan of media (the space allocated to the table, not only the leaves in use)
SELECT 'T2b ' AS info, cost_name, ROUND(IFNULL(cost_value, default_value), 2) AS value
FROM mysql.engine_cost
WHERE engine_name = 'default' AND cost_name IN ('io_block_read_cost', 'memory_block_read_cost')
UNION ALL
SELECT 'T2b ', cost_name, ROUND(IFNULL(cost_value, default_value), 2)
FROM mysql.server_cost
WHERE cost_name = 'row_evaluate_cost'
UNION ALL
SELECT 'T2b ', 'pages allocated to media (DATA_LENGTH / page size)', DATA_LENGTH / @@innodb_page_size
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'media_tracker' AND TABLE_NAME = 'media';

-- T2c  EXPLAIN for the three operations worked out by hand
SET @q_range = 'SELECT * FROM media WHERE release_year BETWEEN 1990 AND 1994';
SET @q_range_scan = 'SELECT * FROM media IGNORE INDEX (idx_media_release_year) WHERE release_year BETWEEN 1990 AND 1994';
CALL qa_explain('T2c LOOKUP  title = ''Load Title 05000'' with the index', 'TREE', @q_title);
CALL qa_explain('T2c LOOKUP  the same without the index (IGNORE INDEX)', 'TREE',
                'SELECT * FROM media IGNORE INDEX (idx_media_title) WHERE title = ''Load Title 05000''');
CALL qa_explain('T2c LOOKUP  release_year = 1990 (133 rows)', 'TREE', @q_year);
CALL qa_explain('T2c RANGE  release_year BETWEEN 1990 AND 1994', 'TREE', @q_range);
CALL qa_explain('T2c RANGE  the same without the index (IGNORE INDEX)', 'TREE', @q_range_scan);
CALL qa_explain('T2c RANGE  wider: 1990-2009, about 26% of the rows', 'TREE',
                'SELECT * FROM media WHERE release_year BETWEEN 1990 AND 2009');
CALL qa_explain('T2c RANGE  wider: 1980-2009, about 40% of the rows', 'TREE',
                'SELECT * FROM media WHERE release_year BETWEEN 1980 AND 2009');
CALL qa_explain('T2c INSERT one media row (EXPLAIN only: nothing is inserted)', 'TREE',
                'INSERT INTO media (title, release_year, summary) VALUES (''New Title'', 1990, ''not inserted'')');

-- T2d  The range, measured: the index examines exactly the matching rows
CALL qa_measure('T2d range 1990-1994', 'index',     @q_range,      @cols_media, 50);
CALL qa_measure('T2d range 1990-1994', 'full scan', @q_range_scan, @cols_media, 50);
SELECT x.name AS test, x.n_index AS matching_rows,
       x.examined_index AS examined_with_index, x.examined_scan AS examined_full_scan,
       ROUND(x.ms_index, 3) AS ms_with_index, ROUND(x.ms_scan, 3) AS ms_full_scan,
       IF(x.examined_index = x.n_index AND x.n_index = x.n_scan AND x.sum_index = x.sum_scan,
          'PASS', 'FAIL') AS result
FROM (SELECT name,
             MAX(IF(phase = 'index',     result_rows,   NULL)) AS n_index,
             MAX(IF(phase = 'full scan', result_rows,   NULL)) AS n_scan,
             MAX(IF(phase = 'index',     rows_examined, NULL)) AS examined_index,
             MAX(IF(phase = 'full scan', rows_examined, NULL)) AS examined_scan,
             MAX(IF(phase = 'index',     avg_ms,        NULL)) AS ms_index,
             MAX(IF(phase = 'full scan', avg_ms,        NULL)) AS ms_scan,
             MAX(IF(phase = 'index',     checksum,      NULL)) AS sum_index,
             MAX(IF(phase = 'full scan', checksum,      NULL)) AS sum_scan
      FROM qa_results
      WHERE name = 'T2d range 1990-1994'
      GROUP BY name) AS x;

-- =====================================================================
-- T3  The rewrites of rewrite_queries.sql on the 10,000-row data
--     The join must return the same rows as its sub-query. Rows read are shown for comparison.
-- =====================================================================
SET @r1_sub  = 'SELECT m.media_id, m.title FROM media AS m
                WHERE m.media_id IN (SELECT h.media_id FROM has_tag AS h
                                     WHERE h.tag_id IN (SELECT rt.tag_id FROM review_tags AS rt
                                                        WHERE rt.user_id = (SELECT u.user_id FROM users AS u
                                                                            WHERE u.username = ''muskan'')))';
SET @r1_join = 'SELECT DISTINCT m.media_id, m.title FROM users AS u
                JOIN review_tags AS rt ON rt.user_id = u.user_id
                JOIN has_tag     AS h  ON h.tag_id   = rt.tag_id
                JOIN media       AS m  ON m.media_id = h.media_id
                WHERE u.username = ''muskan''';
SET @r2_sub  = 'SELECT u.user_id, u.username FROM users AS u
                WHERE NOT EXISTS (SELECT 1 FROM reviews AS r WHERE r.user_id = u.user_id)';
SET @r2_join = 'SELECT u.user_id, u.username FROM users AS u
                LEFT JOIN reviews AS r ON r.user_id = u.user_id
                WHERE r.user_id IS NULL';
SET @r3_sub  = 'SELECT e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
                FROM tv_episodes AS e
                WHERE e.duration_minutes > (SELECT AVG(e2.duration_minutes) FROM tv_episodes AS e2
                                            WHERE e2.media_id = e.media_id)';
SET @r3_join = 'SELECT e.media_id, e.season_number, e.episode_number, e.title, e.duration_minutes
                FROM tv_episodes AS e
                JOIN (SELECT media_id, AVG(duration_minutes) AS avg_minutes
                      FROM tv_episodes GROUP BY media_id) AS a ON a.media_id = e.media_id
                WHERE e.duration_minutes > a.avg_minutes';
SET @cols_r1 = 'q.media_id, q.title';
SET @cols_r2 = 'q.user_id, q.username';
SET @cols_r3 = 'q.media_id, q.season_number, q.episode_number, q.title, q.duration_minutes';

CALL qa_explain('T3 R1 sub-query (IN)', 'TREE', @r1_sub);
CALL qa_explain('T3 R1 join (JOIN + DISTINCT)', 'TREE', @r1_join);
CALL qa_explain('T3 R2 sub-query (NOT EXISTS)', 'TREE', @r2_sub);
CALL qa_explain('T3 R2 join (LEFT JOIN ... IS NULL)', 'TREE', @r2_join);
CALL qa_explain('T3 R3 sub-query (correlated AVG)', 'TREE', @r3_sub);
CALL qa_explain('T3 R3 join (JOIN to grouped averages)', 'TREE', @r3_join);

CALL qa_measure('T3a R1 IN -> JOIN + DISTINCT',         'sub-query', @r1_sub,  @cols_r1, 20);
CALL qa_measure('T3a R1 IN -> JOIN + DISTINCT',         'join',      @r1_join, @cols_r1, 20);
CALL qa_measure('T3b R2 NOT EXISTS -> LEFT JOIN',       'sub-query', @r2_sub,  @cols_r2, 20);
CALL qa_measure('T3b R2 NOT EXISTS -> LEFT JOIN',       'join',      @r2_join, @cols_r2, 20);
CALL qa_measure('T3c R3 correlated AVG -> grouped JOIN', 'sub-query', @r3_sub,  @cols_r3, 20);
CALL qa_measure('T3c R3 correlated AVG -> grouped JOIN', 'join',      @r3_join, @cols_r3, 20);

SELECT x.name AS test,
       x.n_sub AS rows_sub_query, x.n_join AS rows_join,
       x.read_sub AS read_sub_query, x.read_join,
       ROUND(x.ms_sub, 3) AS ms_sub_query, ROUND(x.ms_join, 3) AS ms_join,
       IF(x.n_join = x.n_sub AND x.sum_join <=> x.sum_sub, 'PASS', 'FAIL') AS result
FROM (SELECT name,
             MAX(IF(phase = 'sub-query', result_rows, NULL)) AS n_sub,
             MAX(IF(phase = 'join',      result_rows, NULL)) AS n_join,
             MAX(IF(phase = 'sub-query', rows_read,   NULL)) AS read_sub,
             MAX(IF(phase = 'join',      rows_read,   NULL)) AS read_join,
             MAX(IF(phase = 'sub-query', avg_ms,      NULL)) AS ms_sub,
             MAX(IF(phase = 'join',      avg_ms,      NULL)) AS ms_join,
             MAX(IF(phase = 'sub-query', checksum,    NULL)) AS sum_sub,
             MAX(IF(phase = 'join',      checksum,    NULL)) AS sum_join
      FROM qa_results
      WHERE name LIKE 'T3%'
      GROUP BY name) AS x
ORDER BY x.name;

-- =====================================================================
-- T4  Selection pushdown through a join
--     Question: who dropped which item?   σ media_status = 'dropped' (tracks ⋈ media)
--       A  the filter after the join, as the SQL is written          σ(tracks ⋈ media)
--       B  the filter before the join, in a derived table            σ(tracks) ⋈ media
--       C  as A, but MySQL is stopped from pushing the filter down: it must build the whole join
--          first (NO_MERGE keeps j as a temporary table, NO_DERIVED_CONDITION_PUSHDOWN keeps the
--          WHERE outside it)
--       D, E  A and B again, without the media_status index (IGNORE INDEX)
-- =====================================================================
SET @p_a = 'SELECT t.user_id, m.media_id, m.title
            FROM tracks AS t JOIN media AS m ON m.media_id = t.media_id
            WHERE t.media_status = ''dropped''';
SET @p_b = 'SELECT t.user_id, m.media_id, m.title
            FROM (SELECT user_id, media_id FROM tracks WHERE media_status = ''dropped'') AS t
            JOIN media AS m ON m.media_id = t.media_id';
SET @p_c = 'SELECT /*+ NO_MERGE(j) NO_DERIVED_CONDITION_PUSHDOWN(j) */ j.user_id, j.media_id, j.title
            FROM (SELECT t.user_id, t.media_status, m.media_id, m.title
                  FROM tracks AS t JOIN media AS m ON m.media_id = t.media_id) AS j
            WHERE j.media_status = ''dropped''';
SET @p_d = 'SELECT t.user_id, m.media_id, m.title
            FROM tracks AS t IGNORE INDEX (idx_tracks_media_status)
            JOIN media AS m ON m.media_id = t.media_id
            WHERE t.media_status = ''dropped''';
SET @p_e = 'SELECT t.user_id, m.media_id, m.title
            FROM (SELECT user_id, media_id FROM tracks IGNORE INDEX (idx_tracks_media_status)
                  WHERE media_status = ''dropped'') AS t
            JOIN media AS m ON m.media_id = t.media_id';
SET @cols_p = 'q.user_id, q.media_id, q.title';

CALL qa_explain('T4 A  filter after the join (as written)', 'TREE', @p_a);
CALL qa_explain('T4 B  filter before the join (derived table)', 'TREE', @p_b);
CALL qa_explain('T4 C  filter after the join, pushdown blocked', 'TREE', @p_c);
CALL qa_explain('T4 D  as A, without the media_status index', 'TREE', @p_d);
CALL qa_explain('T4 E  as B, without the media_status index', 'TREE', @p_e);

CALL qa_measure('T4', 'A filter after join (as written)',   @p_a, @cols_p, 20);
CALL qa_measure('T4', 'B filter before join',               @p_b, @cols_p, 20);
CALL qa_measure('T4', 'C after join, pushdown blocked',     @p_c, @cols_p, 20);
CALL qa_measure('T4', 'D as A, no status index',            @p_d, @cols_p, 20);
CALL qa_measure('T4', 'E as B, no status index',            @p_e, @cols_p, 20);

SET @rows_a     = (SELECT result_rows FROM qa_results WHERE name = 'T4' AND phase LIKE 'A %');
SET @checksum_a = (SELECT checksum    FROM qa_results WHERE name = 'T4' AND phase LIKE 'A %');
SELECT CONCAT('T4 ', phase) AS version,
       rows_examined, rows_read, ROUND(avg_ms, 3) AS avg_ms, result_rows,
       IF(result_rows = @rows_a AND checksum = @checksum_a, 'PASS', 'FAIL') AS same_rows_as_A
FROM qa_results
WHERE name = 'T4'
ORDER BY phase;

SET @read_a = (SELECT rows_read FROM qa_results WHERE name = 'T4' AND phase LIKE 'A %');
SET @read_b = (SELECT rows_read FROM qa_results WHERE name = 'T4' AND phase LIKE 'B %');
SET @read_c = (SELECT rows_read FROM qa_results WHERE name = 'T4' AND phase LIKE 'C %');
SET @read_d = (SELECT rows_read FROM qa_results WHERE name = 'T4' AND phase LIKE 'D %');
SET @read_e = (SELECT rows_read FROM qa_results WHERE name = 'T4' AND phase LIKE 'E %');

-- A finding, not a pass/fail check: does writing the filter before the join change the plan?
SELECT 'T4f after (A) vs before (B) the join: rows read' AS finding,
       CONCAT(@read_a, ' vs ', @read_b) AS measured,
       IF(@read_a = @read_b AND @read_d = @read_e,
          'SAME PLAN: MySQL already pushes the filter below the join',
          'DIFFERENT PLANS: compare the EXPLAIN output above') AS result;

SELECT 'T4g pushdown pays: B reads fewer rows than C' AS test,
       CONCAT(@read_b, ' vs ', @read_c) AS measured,
       CONCAT(ROUND(100 * (@read_c - @read_b) / @read_c, 1), '% fewer') AS saving,
       IF(@read_b < @read_c, 'PASS', 'FAIL') AS result;
SELECT 'T4h without the index, pushdown still pays: E vs C' AS test,
       CONCAT(@read_e, ' vs ', @read_c) AS measured,
       CONCAT(ROUND(100 * (@read_c - @read_e) / @read_c, 1), '% fewer') AS saving,
       IF(@read_e < @read_c, 'PASS', 'FAIL') AS result;

-- =====================================================================
-- Clean up (the indexes stay)
-- =====================================================================
DROP PROCEDURE qa_measure;
DROP PROCEDURE qa_explain;
DROP PROCEDURE qa_drop_index;
DROP TEMPORARY TABLE qa_results;
