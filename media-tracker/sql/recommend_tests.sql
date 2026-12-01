-- recommend_tests.sql
-- 17 PASS/FAIL checks for recommend.sql. The expected lists were worked out by hand from seed_data.sql.
--
--   T1  Ranked lists           T4  What is never recommended
--   T2  Friend boost           T5  Edge cases and invalid input
--   T3  Group boost and ties   T6  Nothing changed
--
-- A list is written as media_id:rank:score, joined with commas; "(none)" means an empty list.
-- Vibes: 1 The Secret History (book)   dark academia, mystery, melancholy
--        2 Twin Peaks (TV show)        mystery, melancholy
--        3 Knives Out (movie)          mystery, cozy
--        4 Serial (podcast)            mystery
--        5 Moonlight Sonata (song)     melancholy, dark academia
--        6 Dead Poets Society (movie)  dark academia, melancholy
--        7 Clair de Lune (song)        melancholy, cozy
-- grace (3) tracks item 2 and follows only muskan (1), who finished item 1. Everyone is in
-- group 1, which recommends items 2 and 4.
--
-- Every change is rolled back, so it can be rerun. Run it on the seed data only (before load_csv.sql
-- or load_10k.sql, which add media). run_all.sql already does this.
--
-- Run with:  mysql -t -u root -p < recommend_tests.sql

USE media_tracker;

-- Helpers (created before any transaction, because CREATE PROCEDURE ends a transaction)
DROP PROCEDURE IF EXISTS check_list;
DROP PROCEDURE IF EXISTS check_refused;

DELIMITER //

-- Compares a whole ranked list with the expected one
CREATE PROCEDURE check_list(IN test_name VARCHAR(100), IN p_username VARCHAR(50),
                            IN p_media_id INT, IN expected TEXT)
BEGIN
    DECLARE actual TEXT;
    CALL score_recommendations(p_username, p_media_id);
    SET actual = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', media_id, rank_no, score)
                                               ORDER BY rank_no, title, media_id), '(none)')
                  FROM recommendations);
    SELECT test_name AS test, expected, actual, IF(actual <=> expected, 'PASS', 'FAIL') AS result;
END//

-- Makes a call that must be refused with the expected message
CREATE PROCEDURE check_refused(IN test_name VARCHAR(100), IN p_username VARCHAR(50),
                               IN p_media_id INT, IN p_limit INT, IN expected TEXT)
BEGIN
    DECLARE actual TEXT DEFAULT 'no error';
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 actual = MESSAGE_TEXT;
    CALL recommend_media(p_username, p_media_id, p_limit);
    SELECT test_name AS test, expected, actual, IF(actual <=> expected, 'PASS', 'FAIL') AS result;
END//

DELIMITER ;

-- ---------------------------------------------------------------------
-- T1  Ranked lists
-- ---------------------------------------------------------------------
-- What a user sees
CALL recommend_media('grace', 2, 3);

-- 2 vibes, so 30 each. Item 1: 2 x 30 + 25 (muskan finished it). Item 4: 30 + 15 (group 1)
CALL check_list('T1a grace picked Twin Peaks', 'grace', 2,
                '1:1:85.00,4:2:45.00,7:3:30.00,6:3:30.00,3:3:30.00,5:3:30.00');

-- 3 vibes, so 20 each. Two items tie for 1st, so the next rank is 3. grace tracks item 2
CALL check_list('T1b grace picked The Secret History', 'grace', 1,
                '6:1:40.00,5:1:40.00,4:3:35.00,7:4:20.00,3:4:20.00');

-- ---------------------------------------------------------------------
-- T2  Friend boost (T1b again, where Clair de Lune, item 7, has 20)
-- ---------------------------------------------------------------------
START TRANSACTION;
INSERT INTO tracks (user_id, media_id, media_status) VALUES (1, 7, 'dropped'), (2, 7, 'finished');
CALL check_list('T2a dropped, or finished by someone not followed: no boost', 'grace', 1,
                '6:1:40.00,5:1:40.00,4:3:35.00,7:4:20.00,3:4:20.00');

UPDATE tracks SET media_status = 'finished' WHERE user_id = 1 AND media_id = 7;
DELETE FROM tracks WHERE user_id = 2 AND media_id = 7;
CALL check_list('T2b finished by a followed person: +25', 'grace', 1,
                '7:1:45.00,6:2:40.00,5:2:40.00,4:4:35.00,3:5:20.00');

INSERT INTO friends (follower_id, followed_id) VALUES (3, 2);
CALL check_list('T2c finished by 1 of 2 followed people: +12.5', 'grace', 1,
                '6:1:40.00,5:1:40.00,4:3:35.00,7:4:32.50,3:5:20.00');
ROLLBACK;

-- ---------------------------------------------------------------------
-- T3  Group boost and ties (T1b again, where Serial, item 4, has 20 + 15)
-- ---------------------------------------------------------------------
-- Without the boost, Serial ties with items 7 and 3 on 20. It still ranks first of the three:
-- its only vibe is shared (focus 1), against 1 of 2 for the others (focus 0.5)
START TRANSACTION;
DELETE FROM member_of WHERE group_id = 1 AND user_id = 3;
CALL check_list('T3a not in the group: no boost, closer match wins the tie', 'grace', 1,
                '6:1:40.00,5:1:40.00,4:3:20.00,7:4:20.00,3:4:20.00');
ROLLBACK;

START TRANSACTION;
INSERT INTO user_groups (group_id, group_name, creator_id) VALUES (971, 'Second Group', 2);
INSERT INTO member_of (group_id, user_id) VALUES (971, 3);
CALL check_list('T3b recommended by 1 of 2 groups: +7.5', 'grace', 1,
                '6:1:40.00,5:1:40.00,4:3:27.50,7:4:20.00,3:4:20.00');

-- Serial now has 2 friends and 2 groups behind it: 20 + 25 + 15. Item 6, 5, 7 and 3 are unchanged
INSERT INTO recommends (group_id, media_id) VALUES (971, 4);
INSERT INTO friends (follower_id, followed_id) VALUES (3, 2);
INSERT INTO tracks (user_id, media_id, media_status) VALUES (1, 4, 'finished'), (2, 4, 'finished');
CALL check_list('T3c 2 friends and 2 groups do not multiply', 'grace', 1,
                '4:1:60.00,6:2:40.00,5:2:40.00,7:4:20.00,3:4:20.00');
ROLLBACK;

-- ---------------------------------------------------------------------
-- T4  What is never recommended
-- ---------------------------------------------------------------------
-- Clair de Lune (7) shares melancholy, but it is a song too
CALL check_list('T4a the picked item and its type', 'divina', 5,
                '1:1:85.00,6:2:60.00,2:3:45.00');

-- T1b leaves out Twin Peaks because grace tracks it. Once untracked, it is listed: 40 + 15
START TRANSACTION;
DELETE FROM tracks WHERE user_id = 3 AND media_id = 2;
CALL check_list('T4b a tracked item (listed once untracked)', 'grace', 1,
                '2:1:55.00,6:2:40.00,5:2:40.00,4:4:35.00,7:5:20.00,3:5:20.00');
ROLLBACK;

-- Clair de Lune does not have Serial's only vibe, so even both boosts must not add it
START TRANSACTION;
INSERT INTO tracks (user_id, media_id, media_status) VALUES (1, 7, 'finished');
INSERT INTO recommends (group_id, media_id) VALUES (1, 7);
CALL check_list('T4c an item with no shared vibe, even if boosted', 'grace', 4,
                '1:1:85.00,3:2:60.00');
ROLLBACK;

-- ---------------------------------------------------------------------
-- T5  Edge cases and invalid input
-- ---------------------------------------------------------------------
START TRANSACTION;
DELETE FROM friends   WHERE follower_id = 3;
DELETE FROM member_of WHERE user_id = 3;
CALL check_list('T5a no friends or groups: vibes only', 'grace', 2,
                '1:1:60.00,4:2:30.00,7:3:30.00,6:3:30.00,3:3:30.00,5:3:30.00');

DELETE FROM has_tag WHERE media_id = 4;
CALL check_list('T5b the picked item has no vibes', 'grace', 4, '(none)');
ROLLBACK;

CALL check_refused('T5c unknown user',  'nobody', 1,    5, 'Unknown username');
CALL check_refused('T5d unknown item',  'grace',  9999, 5, 'Unknown media item, or it has no type');
CALL check_refused('T5e limit below 1', 'grace',  1,    0, 'The limit must be at least 1');

-- ---------------------------------------------------------------------
-- T6  Nothing changed: has_tag, tracks, friends, user_groups, member_of, recommends
-- ---------------------------------------------------------------------
SET @actual = (SELECT CONCAT_WS(',', (SELECT COUNT(*) FROM has_tag),
                                     (SELECT COUNT(*) FROM tracks),
                                     (SELECT COUNT(*) FROM friends),
                                     (SELECT COUNT(*) FROM user_groups),
                                     (SELECT COUNT(*) FROM member_of),
                                     (SELECT COUNT(*) FROM recommends)));
SELECT 'T6 row counts unchanged' AS test, '14,3,3,1,3,2' AS expected, @actual AS actual,
       IF(@actual <=> '14,3,3,1,3,2', 'PASS', 'FAIL') AS result;

-- Clean up
DROP PROCEDURE check_list;
DROP PROCEDURE check_refused;
DROP TEMPORARY TABLE IF EXISTS recommendations;
