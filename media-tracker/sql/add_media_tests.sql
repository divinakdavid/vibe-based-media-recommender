-- add_media_tests.sql
-- ACID (atomicity) evidence for add_media(): row counts before and after each call.
--   A good call adds exactly 2 rows (media + child; plus one has_tag row per vibe).
--   A failing call changes NO table, whichever step failed.
-- Run from this folder:  mysql -uroot -t < add_media_tests.sql   (part of run_all.sql)
-- Cleans up after itself: the test items are deleted at the end (the seed data is unchanged).

USE media_tracker;

DROP PROCEDURE IF EXISTS atm_case;
DROP TEMPORARY TABLE IF EXISTS atm_results;
CREATE TEMPORARY TABLE atm_results (
    seq INT AUTO_INCREMENT PRIMARY KEY,
    test VARCHAR(70), rows_before INT, rows_after INT, rows_added INT,
    expected_added INT, error_no INT, expected_error INT, result VARCHAR(4));

DELIMITER //
CREATE PROCEDURE atm_case(IN p_test VARCHAR(70), IN p_type VARCHAR(10), IN p_title VARCHAR(255),
    IN p_year INT, IN p_person VARCHAR(255), IN p_isbn VARCHAR(13), IN p_number DECIMAL(5,2),
    IN p_tags VARCHAR(500), IN p_expected_added INT, IN p_expected_error INT)
BEGIN
    DECLARE v_before INT; DECLARE v_after INT; DECLARE v_errno INT DEFAULT 0; DECLARE v_id INT;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        BEGIN GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO; END;

    SET v_before = (SELECT (SELECT COUNT(*) FROM media) + (SELECT COUNT(*) FROM books)
        + (SELECT COUNT(*) FROM tv_shows) + (SELECT COUNT(*) FROM movies)
        + (SELECT COUNT(*) FROM podcasts) + (SELECT COUNT(*) FROM songs)
        + (SELECT COUNT(*) FROM has_tag));
    CALL add_media(p_type, p_title, p_year, 'test item', p_person, p_isbn, p_number, p_tags, v_id);
    SET v_after = (SELECT (SELECT COUNT(*) FROM media) + (SELECT COUNT(*) FROM books)
        + (SELECT COUNT(*) FROM tv_shows) + (SELECT COUNT(*) FROM movies)
        + (SELECT COUNT(*) FROM podcasts) + (SELECT COUNT(*) FROM songs)
        + (SELECT COUNT(*) FROM has_tag));
    INSERT INTO atm_results (test, rows_before, rows_after, rows_added, expected_added,
                             error_no, expected_error, result)
    VALUES (p_test, v_before, v_after, v_after - v_before, p_expected_added, v_errno, p_expected_error,
            IF(v_after - v_before = p_expected_added AND v_errno = p_expected_error
               AND (v_errno = 0) = (v_id IS NOT NULL), 'PASS', 'FAIL'));
END//
DELIMITER ;

SET @first_test_id = (SELECT IFNULL(MAX(media_id), 0) + 1 FROM media);

-- Good calls: exactly 2 rows (media + child), or 2 + one per vibe
CALL atm_case('G1 movie, no vibes -> 2 rows',        'movie',   'ATM Movie',   2020, 'A Director', NULL, 120, NULL, 2, 0);
CALL atm_case('G2 book, no vibes -> 2 rows',         'book',    'ATM Book',    2001, 'An Author', '9780140449136', 300, NULL, 2, 0);
CALL atm_case('G3 song, no vibes -> 2 rows',         'song',    'ATM Song',    1999, 'An Artist', NULL, 4.5, '', 2, 0);
CALL atm_case('G4 tv_show, no vibes -> 2 rows',      'tv_show', 'ATM Show',    2010, 'A Creator', NULL, NULL, NULL, 2, 0);
CALL atm_case('G5 podcast, no vibes -> 2 rows',      'podcast', 'ATM Podcast', 2015, 'A Host', NULL, NULL, NULL, 2, 0);
CALL atm_case('G6 movie with 2 vibes -> 4 rows',     'movie',   'ATM Movie 2', 2021, 'A Director', NULL, 100, 'mystery, cozy', 4, 0);

-- Failing calls: 0 rows changed, whichever step fails
CALL atm_case('F1 media CHECK fails (blank title)',        'movie', '   ', 2020, 'D', NULL, 100, NULL, 0, 3819);
CALL atm_case('F2 child CHECK fails (movie 601 minutes)',  'movie', 'ATM Bad Movie', 2020, 'D', NULL, 601, NULL, 0, 3819);
CALL atm_case('F3 child CHECK fails (ISBN not digits)',    'book',  'ATM Bad Book', 2000, 'A', 'ABCDEFGHIJ', 10, NULL, 0, 3819);
CALL atm_case('F4 child NOT NULL fails (book, no author)', 'book',  'ATM No Author', 2000, NULL, NULL, 10, NULL, 0, 1048);
CALL atm_case('F5 duplicate ISBN',                         'book',  'ATM Dup ISBN', 2000, 'A', '9780140449136', 10, NULL, 0, 1062);
CALL atm_case('F6 unknown vibe (media + child already in)','movie', 'ATM Bad Vibe', 2020, 'D', NULL, 100, 'nonexistent', 0, 1644);
CALL atm_case('F7 2nd vibe unknown (1st has_tag already in)','movie','ATM Bad Vibe 2', 2020, 'D', NULL, 100, 'mystery, nonexistent', 0, 1644);
CALL atm_case('F8 unknown type',                           'game',  'ATM Game', 2020, 'D', NULL, 100, NULL, 0, 1644);

SELECT seq, test, rows_before, rows_after, rows_added, expected_added, error_no, expected_error, result
FROM atm_results ORDER BY seq;

-- Nothing half-added is left behind: no media without a child, none in two child tables
SELECT 'No media without a child row' AS test,
       COUNT(*) AS violations, IF(COUNT(*) = 0, 'PASS', 'FAIL') AS result
FROM media AS m WHERE m.media_id NOT IN (SELECT media_id FROM books UNION SELECT media_id FROM tv_shows
    UNION SELECT media_id FROM movies UNION SELECT media_id FROM podcasts UNION SELECT media_id FROM songs);

-- Clean up the test items (child and has_tag rows go with them: ON DELETE CASCADE)
DELETE FROM media WHERE media_id >= @first_test_id;
SELECT 'Test items removed: media count is back to the seed' AS test,
       (SELECT COUNT(*) FROM media) AS media_rows, IF((SELECT COUNT(*) FROM media) = 7, 'PASS', 'FAIL') AS result;

DROP PROCEDURE atm_case;
