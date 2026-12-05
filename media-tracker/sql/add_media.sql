-- add_media.sql
-- ACID: atomicity. One procedure that adds a media item, its type-specific row and its vibes
-- in ONE transaction, so either everything is stored or nothing is.
--
--     CALL add_media('movie', 'Tenet', 2020, 'A spy reverses time.', 'Christopher Nolan',
--                    NULL, 150, 'mystery, cozy', @new_id);
--     SELECT @new_id;
--
-- Parameters
--   p_type      'book', 'tv_show', 'movie', 'podcast' or 'song'
--   p_title, p_year, p_summary     go to media (year and summary may be NULL)
--   p_person    the author (book), director (tv_show, movie), host (podcast) or artist (song)
--   p_isbn      books only (NULL for the other types)
--   p_number    page count (book) or duration in decimal minutes (movie, song); NULL for tv_show, podcast
--   p_tags      comma-separated names of EXISTING vibes, such as 'mystery, cozy'; NULL or '' for none
--   p_media_id  OUT: the new media_id, or NULL if the call failed
--
-- What it does, in one transaction:   INSERT media  ->  INSERT the child row  ->  INSERT has_tag rows
--   * Any error (a CHECK, a duplicate ISBN, an unknown vibe, a trigger) rolls back ALL of it and is
--     passed on to the caller unchanged, so a failed call changes no table. The media row is inserted
--     first, so this is exactly the case a plain pair of INSERTs gets wrong: if the child row fails,
--     the media row would stay behind with no type.
--   * That is the "zero child rows" gap triggers.sql cannot close: through this procedure a media item
--     is never stored without its child row. (A direct INSERT INTO media still can; see the README.)
--   * A rolled-back call still uses up an AUTO_INCREMENT id, so media_id values can have gaps.
--
-- Things to know
--   * START TRANSACTION commits anything the caller had open, so call it with no transaction pending.
--   * It runs with the rights of its definer (SQL SECURITY DEFINER), so an account that is granted
--     EXECUTE on it can add media without any INSERT right on the tables. security.sql grants EXECUTE
--     to no account.
--   * Isolation: REPEATABLE READ (MySQL's default) is enough, because the new media_id is brand new, so
--     no other session can be adding a second child row to it. See docs/acid.md.
--
-- Part of run_all.sql. Safe to run again (the procedure is dropped first).
-- Tested by add_media_tests.sql.

USE media_tracker;

DROP PROCEDURE IF EXISTS add_media;

DELIMITER //

CREATE PROCEDURE add_media(
    IN  p_type      VARCHAR(10),
    IN  p_title     VARCHAR(255),
    IN  p_year      INT,
    IN  p_summary   TEXT,
    IN  p_person    VARCHAR(255),
    IN  p_isbn      VARCHAR(13),
    IN  p_number    DECIMAL(5,2),
    IN  p_tags      VARCHAR(500),
    OUT p_media_id  INT)
    SQL SECURITY DEFINER
BEGIN
    DECLARE v_id    INT;
    DECLARE v_rest  VARCHAR(500);
    DECLARE v_name  VARCHAR(500);
    DECLARE v_pos   INT;
    DECLARE v_tag   INT;

    -- Any error: undo everything this call did, report no id, and pass the original error on.
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_media_id = NULL;
        RESIGNAL;
    END;

    SET p_media_id = NULL;

    IF p_type IS NULL OR p_type NOT IN ('book', 'tv_show', 'movie', 'podcast', 'song') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'add_media: type must be book, tv_show, movie, podcast or song';
    END IF;

    START TRANSACTION;

    -- 1) the media row
    INSERT INTO media (title, release_year, summary) VALUES (p_title, p_year, p_summary);
    SET v_id = LAST_INSERT_ID();

    -- 2) its child row: the table it goes into IS the item's type
    CASE p_type
        WHEN 'book'    THEN INSERT INTO books    (media_id, author, isbn, page_count)
                            VALUES (v_id, p_person, p_isbn, p_number);
        WHEN 'tv_show' THEN INSERT INTO tv_shows (media_id, director)
                            VALUES (v_id, p_person);
        WHEN 'movie'   THEN INSERT INTO movies   (media_id, director, duration_minutes)
                            VALUES (v_id, p_person, p_number);
        WHEN 'podcast' THEN INSERT INTO podcasts (media_id, host)
                            VALUES (v_id, p_person);
        WHEN 'song'    THEN INSERT INTO songs    (media_id, artist, duration_minutes)
                            VALUES (v_id, p_person, p_number);
    END CASE;

    -- 3) its vibes, one has_tag row per name in the list; an unknown name is an error
    SET v_rest = TRIM(COALESCE(p_tags, ''));
    WHILE CHAR_LENGTH(v_rest) > 0 DO
        SET v_pos = LOCATE(',', v_rest);
        IF v_pos = 0 THEN
            SET v_name = TRIM(v_rest);
            SET v_rest = '';
        ELSE
            SET v_name = TRIM(LEFT(v_rest, v_pos - 1));
            SET v_rest = TRIM(SUBSTRING(v_rest, v_pos + 1));
        END IF;

        IF CHAR_LENGTH(v_name) > 0 THEN
            SET v_tag = (SELECT tag_id FROM tag WHERE name = v_name);
            IF v_tag IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'add_media: unknown vibe (add it to tag first)';
            END IF;
            INSERT INTO has_tag (media_id, tag_id) VALUES (v_id, v_tag);
        END IF;
    END WHILE;

    COMMIT;
    SET p_media_id = v_id;
END//

DELIMITER ;
