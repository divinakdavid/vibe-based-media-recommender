-- constraint_tests.sql
-- Evidence that the triggers (triggers.sql) and the 7 new CHECK
-- constraints (checks.sql) work, with the error numbers they are measured by.
--
--   T1  Trigger, INSERT: a second child row for a media item is refused with error 1644,
--       for all 20 combinations (5 child tables x the 4 other tables); a first child row is fine
--   T2  Trigger, UPDATE: re-pointing a child row to a media item that already has another
--       child is refused with 1644 (the gap an insert-only trigger would leave); other updates are fine
--   T3  Each new CHECK constraint refuses a bad row with error 3819, and accepts its boundary value
--   T4  The audit rules still hold: no media item in two child tables or in none; 10 triggers and
--       27 CHECK constraints exist. (The full 24-row audit is integrity_audit.sql: 0 violations.)
--   T5  Everything was rolled back
--
-- Statements that must fail are run through the helper expect_outcome, which catches the error
-- and compares its number with the expected one, so no --force is needed. The last column shows
-- MySQL's own error message. Everything runs inside transactions that are rolled back, so the file
-- can be run any number of times. Run it after seed_data.sql and BEFORE load_csv.sql.

USE media_tracker;

SET FOREIGN_KEY_CHECKS = 1;

-- Helpers (created before any transaction, because CREATE PROCEDURE ends a transaction)
DROP PROCEDURE IF EXISTS expect_outcome;
DROP PROCEDURE IF EXISTS second_child_refusals;

DELIMITER //
CREATE PROCEDURE expect_outcome(IN test_name VARCHAR(100), IN stmt TEXT, IN expected VARCHAR(10))
BEGIN
    DECLARE err_no  INT  DEFAULT 0;
    DECLARE err_msg TEXT DEFAULT '';
    DECLARE actual  VARCHAR(10);
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 err_no = MYSQL_ERRNO, err_msg = MESSAGE_TEXT;

    SET @stmt_to_run = stmt;
    PREPARE s FROM @stmt_to_run;
    IF err_no = 0 THEN
        EXECUTE s;
        DEALLOCATE PREPARE s;
    END IF;

    SET actual = IF(err_no = 0, 'OK', CAST(err_no AS CHAR));
    SELECT test_name                           AS test,
           expected                            AS expected,
           actual                              AS actual,
           IF(actual = expected, 'PASS', 'FAIL') AS result,
           LEFT(err_msg, 110)                  AS error_message;
END//

-- Tries to give each of the seed's five media items (1 book, 2 TV show, 3 movie, 4 podcast,
-- 5 song) a row in each of the OTHER four child tables, and counts the refusals with error 1644.
CREATE PROCEDURE second_child_refusals(OUT refused INT, OUT attempts INT)
BEGIN
    DECLARE src INT;
    DECLARE tgt INT;
    DECLARE err_no INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 err_no = MYSQL_ERRNO;

    SET refused = 0, attempts = 0, src = 1;
    WHILE src <= 5 DO
        SET tgt = 1;
        WHILE tgt <= 5 DO
            IF tgt <> src THEN
                SET err_no = 0;
                SET @second_child_sql = CASE tgt
                    WHEN 1 THEN CONCAT('INSERT INTO books    VALUES (', src, ', ''x'', ''1234567890'', 100)')
                    WHEN 2 THEN CONCAT('INSERT INTO tv_shows VALUES (', src, ', ''x'')')
                    WHEN 3 THEN CONCAT('INSERT INTO movies   VALUES (', src, ', ''x'', 90)')
                    WHEN 4 THEN CONCAT('INSERT INTO podcasts VALUES (', src, ', ''x'')')
                    WHEN 5 THEN CONCAT('INSERT INTO songs    VALUES (', src, ', ''x'', 3)')
                END;
                PREPARE st FROM @second_child_sql;
                EXECUTE st;
                DEALLOCATE PREPARE st;
                SET attempts = attempts + 1;
                IF err_no = 1644 THEN
                    SET refused = refused + 1;
                END IF;
            END IF;
            SET tgt = tgt + 1;
        END WHILE;
        SET src = src + 1;
    END WHILE;
END//
DELIMITER ;

-- =====================================================================
-- T1  TRIGGER, INSERT: one child table per media item
-- =====================================================================
START TRANSACTION;

-- T1a  20 attempts: every media item into each of the other four child tables
CALL second_child_refusals(@refused, @attempts);
SELECT 'T1a second child row refused (error 1644), 20 of 20' AS test, '20 of 20' AS expected,
       CONCAT(@refused, ' of ', @attempts) AS actual,
       IF(@refused = 20 AND @attempts = 20, 'PASS', 'FAIL') AS result;

-- T1b  The refusals changed nothing: books, tv_shows, movies, podcasts, songs still hold 1,1,2,1,2 rows
SET @actual = CONCAT_WS(',', (SELECT COUNT(*) FROM books),    (SELECT COUNT(*) FROM tv_shows),
                             (SELECT COUNT(*) FROM movies),   (SELECT COUNT(*) FROM podcasts),
                             (SELECT COUNT(*) FROM songs));
SELECT 'T1b the refused inserts changed nothing' AS test, '1,1,2,1,2' AS expected, @actual AS actual,
       IF(@actual = '1,1,2,1,2', 'PASS', 'FAIL') AS result;

-- T1c  A media item's FIRST child row is still accepted (a new item 950 gets one book row)
INSERT INTO media (media_id, title, release_year, summary) VALUES (950, 'Trigger test item', 2020, 'x');
CALL expect_outcome('T1c first child row is accepted',
    'INSERT INTO books (media_id, author, isbn, page_count) VALUES (950, ''A'', ''0987654321'', 100)', 'OK');

-- T1d  ... and then a second child row for 950 is refused, whichever table it goes to
CALL expect_outcome('T1d 950 is now a book: movies row refused',
    'INSERT INTO movies (media_id, director, duration_minutes) VALUES (950, ''D'', 90)', '1644');
ROLLBACK;

-- =====================================================================
-- T2  TRIGGER, UPDATE: re-pointing a child row
-- =====================================================================
START TRANSACTION;

-- T2a  The Secret History's book row moved to media 3 (Knives Out, a movie) is refused
CALL expect_outcome('T2a UPDATE book to a movie''s media_id refused',
    'UPDATE books SET media_id = 3 WHERE media_id = 1', '1644');

-- T2b  A movie row moved to media 1 (a book) is refused
CALL expect_outcome('T2b UPDATE movie to a book''s media_id refused',
    'UPDATE movies SET media_id = 1 WHERE media_id = 3', '1644');

-- T2c  Updating any other column is not affected (media_id does not change)
CALL expect_outcome('T2c UPDATE page_count is accepted',
    'UPDATE books SET page_count = 600 WHERE media_id = 1', 'OK');

-- T2d  Re-pointing a row to a media item that has NO other child row is allowed
INSERT INTO media (media_id, title, release_year, summary) VALUES (951, 'Trigger test item 2', 2020, 'x');
CALL expect_outcome('T2d UPDATE song to a media item with no child',
    'UPDATE songs SET media_id = 951 WHERE media_id = 7', 'OK');
ROLLBACK;

-- =====================================================================
-- T3  NEW CHECK CONSTRAINTS: a bad row is refused with 3819, the boundary value is accepted
-- =====================================================================
START TRANSACTION;

-- chk_username_chars (users)
CALL expect_outcome('T3a chk_username_chars: space in username',
    'INSERT INTO users (username, email, password_hash) VALUES (''bad name'', ''bad.name@example.com'', REPEAT(''x'', 30))', '3819');
CALL expect_outcome('T3a chk_username_chars: letters, digits, _ . - accepted',
    'INSERT INTO users (username, email, password_hash) VALUES (''ok.name-9_x'', ''ok.name@example.com'', REPEAT(''x'', 30))', 'OK');

-- chk_isbn_digits (books); an unknown ISBN (NULL) is fine
CALL expect_outcome('T3b chk_isbn_digits: letters in the ISBN',
    'UPDATE books SET isbn = ''97814000317AB'' WHERE media_id = 1', '3819');
CALL expect_outcome('T3b chk_isbn_digits: NULL (unknown) accepted',
    'UPDATE books SET isbn = NULL WHERE media_id = 1', 'OK');

-- chk_tag_lowercase (tag)
CALL expect_outcome('T3c chk_tag_lowercase: capital letter',
    'INSERT INTO tag (name) VALUES (''Rainy Day'')', '3819');
CALL expect_outcome('T3c chk_tag_lowercase: space at the end',
    'INSERT INTO tag (name) VALUES (''rainy day '')', '3819');
CALL expect_outcome('T3c chk_tag_lowercase: lower case accepted',
    'INSERT INTO tag (name) VALUES (''rainy day'')', 'OK');

-- chk_movie_duration_max (movies): 600 minutes is the ceiling
CALL expect_outcome('T3d chk_movie_duration_max: 601 minutes',
    'UPDATE movies SET duration_minutes = 601 WHERE media_id = 3', '3819');
CALL expect_outcome('T3d chk_movie_duration_max: 600 accepted',
    'UPDATE movies SET duration_minutes = 600 WHERE media_id = 3', 'OK');

-- chk_song_duration_max (songs): 120 minutes is the ceiling
CALL expect_outcome('T3e chk_song_duration_max: 121 minutes',
    'UPDATE songs SET duration_minutes = 121 WHERE media_id = 5', '3819');
CALL expect_outcome('T3e chk_song_duration_max: 120 accepted',
    'UPDATE songs SET duration_minutes = 120 WHERE media_id = 5', 'OK');

-- chk_tv_episode_duration_max (tv_episodes): 600 minutes is the ceiling
CALL expect_outcome('T3f chk_tv_episode_duration_max: 601 minutes',
    'UPDATE tv_episodes SET duration_minutes = 601 WHERE media_id = 2 AND season_number = 1 AND episode_number = 1', '3819');
CALL expect_outcome('T3f chk_tv_episode_duration_max: 600 accepted',
    'UPDATE tv_episodes SET duration_minutes = 600 WHERE media_id = 2 AND season_number = 1 AND episode_number = 1', 'OK');

-- chk_podcast_episode_duration_max (podcast_episodes): 600 minutes is the ceiling
CALL expect_outcome('T3g chk_podcast_episode_duration_max: 601 minutes',
    'UPDATE podcast_episodes SET duration_minutes = 601 WHERE media_id = 4 AND episode_number = 1', '3819');
CALL expect_outcome('T3g chk_podcast_episode_duration_max: 600 accepted',
    'UPDATE podcast_episodes SET duration_minutes = 600 WHERE media_id = 4 AND episode_number = 1', 'OK');
ROLLBACK;

-- =====================================================================
-- T4  The audit rules still hold, and the pieces are all installed
-- =====================================================================

-- T4a  No media item is in two or more child tables (audit check 24)
SET @actual = (
    SELECT COUNT(*) FROM media m
    LEFT JOIN books    b  ON b.media_id  = m.media_id
    LEFT JOIN tv_shows tv ON tv.media_id = m.media_id
    LEFT JOIN movies   mo ON mo.media_id = m.media_id
    LEFT JOIN podcasts p  ON p.media_id  = m.media_id
    LEFT JOIN songs    s  ON s.media_id  = m.media_id
    WHERE (b.media_id IS NOT NULL) + (tv.media_id IS NOT NULL) + (mo.media_id IS NOT NULL)
        + (p.media_id IS NOT NULL) + (s.media_id IS NOT NULL) > 1);
SELECT 'T4a media in two or more child tables' AS test, 0 AS expected, @actual AS actual,
       IF(@actual = 0, 'PASS', 'FAIL') AS result;

-- T4b  No media item is in no child table (audit check 23)
SET @actual = (
    SELECT COUNT(*) FROM media m
    LEFT JOIN books    b  ON b.media_id  = m.media_id
    LEFT JOIN tv_shows tv ON tv.media_id = m.media_id
    LEFT JOIN movies   mo ON mo.media_id = m.media_id
    LEFT JOIN podcasts p  ON p.media_id  = m.media_id
    LEFT JOIN songs    s  ON s.media_id  = m.media_id
    WHERE b.media_id IS NULL AND tv.media_id IS NULL AND mo.media_id IS NULL
      AND p.media_id IS NULL AND s.media_id IS NULL);
SELECT 'T4b media in no child table' AS test, 0 AS expected, @actual AS actual,
       IF(@actual = 0, 'PASS', 'FAIL') AS result;

-- T4c  All 10 triggers and all 27 CHECK constraints are installed
SET @actual = CONCAT(
    (SELECT COUNT(*) FROM information_schema.TRIGGERS
      WHERE TRIGGER_SCHEMA = 'media_tracker' AND TRIGGER_NAME LIKE 'trg\_%\_one\_child\_%'), ' triggers, ',
    (SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS
      WHERE CONSTRAINT_SCHEMA = 'media_tracker'), ' checks');
SELECT 'T4c triggers and CHECK constraints installed' AS test, '10 triggers, 27 checks' AS expected,
       @actual AS actual, IF(@actual = '10 triggers, 27 checks', 'PASS', 'FAIL') AS result;

-- =====================================================================
-- T5  Everything was rolled back: seed row counts for
--     users, tag, media, books, tv_shows, movies, podcasts, songs
-- =====================================================================
SET @actual = CONCAT_WS(',',
    (SELECT COUNT(*) FROM users),    (SELECT COUNT(*) FROM tag),      (SELECT COUNT(*) FROM media),
    (SELECT COUNT(*) FROM books),    (SELECT COUNT(*) FROM tv_shows), (SELECT COUNT(*) FROM movies),
    (SELECT COUNT(*) FROM podcasts), (SELECT COUNT(*) FROM songs));
SELECT 'T5 data back to the seed row counts' AS test, '3,4,7,1,1,2,1,2' AS expected, @actual AS actual,
       IF(@actual = '3,4,7,1,1,2,1,2', 'PASS', 'FAIL') AS result;

DROP PROCEDURE IF EXISTS expect_outcome;
DROP PROCEDURE IF EXISTS second_child_refusals;
