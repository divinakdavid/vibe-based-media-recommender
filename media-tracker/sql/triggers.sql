-- triggers.sql
-- Triggers that make "each media item is in exactly ONE child table" a rule the database enforces.
--
-- The problem: books, tv_shows, movies, podcasts and songs each have media_id as their primary key
-- and a foreign key to media. That stops a duplicate row INSIDE one child table, but nothing stops
-- media 3 (a movie) from also getting a row in books, and a CHECK constraint cannot look at another
-- table, but a trigger can.
--
-- The rule:   for every child table T:  pi_media_id(T) intersect pi_media_id(every other child) = empty set
-- The fix:    1. A BEFORE INSERT trigger on each child table refuses the new row if the media item already
--             has a row in any OTHER child table.
--             2. A BEFORE UPDATE trigger does the same when a row is re-pointed to another media_id,
--             because without it an UPDATE of media_id would walk around the INSERT trigger.
--
-- 10 triggers: 5 child tables x (insert, update). Each only looks at the four OTHER child tables,
-- so adding a normal first child row, or updating any column except media_id, is never affected.
--
-- What this does NOT fix (a trigger cannot, so integrity_audit.sql still reports it):
--   a media row with NO child row. The media row has to be inserted first, so at that moment it
--   legitimately has no child yet; MySQL has no deferred constraints to check it at commit.
--
-- Safe to run again: each trigger is dropped first.

USE media_tracker;

DELIMITER //

-- ---------------- books ----------------
DROP TRIGGER IF EXISTS trg_books_one_child_insert//
CREATE TRIGGER trg_books_one_child_insert
BEFORE INSERT ON books FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DROP TRIGGER IF EXISTS trg_books_one_child_update//
CREATE TRIGGER trg_books_one_child_update
BEFORE UPDATE ON books FOR EACH ROW
BEGIN
    IF NEW.media_id <> OLD.media_id AND (
           EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id)
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

-- ---------------- tv_shows ----------------
DROP TRIGGER IF EXISTS trg_tv_shows_one_child_insert//
CREATE TRIGGER trg_tv_shows_one_child_insert
BEFORE INSERT ON tv_shows FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DROP TRIGGER IF EXISTS trg_tv_shows_one_child_update//
CREATE TRIGGER trg_tv_shows_one_child_update
BEFORE UPDATE ON tv_shows FOR EACH ROW
BEGIN
    IF NEW.media_id <> OLD.media_id AND (
           EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id)
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

-- ---------------- movies ----------------
DROP TRIGGER IF EXISTS trg_movies_one_child_insert//
CREATE TRIGGER trg_movies_one_child_insert
BEFORE INSERT ON movies FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DROP TRIGGER IF EXISTS trg_movies_one_child_update//
CREATE TRIGGER trg_movies_one_child_update
BEFORE UPDATE ON movies FOR EACH ROW
BEGIN
    IF NEW.media_id <> OLD.media_id AND (
           EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id)
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

-- ---------------- podcasts ----------------
DROP TRIGGER IF EXISTS trg_podcasts_one_child_insert//
CREATE TRIGGER trg_podcasts_one_child_insert
BEFORE INSERT ON podcasts FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DROP TRIGGER IF EXISTS trg_podcasts_one_child_update//
CREATE TRIGGER trg_podcasts_one_child_update
BEFORE UPDATE ON podcasts FOR EACH ROW
BEGIN
    IF NEW.media_id <> OLD.media_id AND (
           EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM songs     WHERE media_id = NEW.media_id)
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

-- ---------------- songs ----------------
DROP TRIGGER IF EXISTS trg_songs_one_child_insert//
CREATE TRIGGER trg_songs_one_child_insert
BEFORE INSERT ON songs FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
    OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DROP TRIGGER IF EXISTS trg_songs_one_child_update//
CREATE TRIGGER trg_songs_one_child_update
BEFORE UPDATE ON songs FOR EACH ROW
BEGIN
    IF NEW.media_id <> OLD.media_id AND (
           EXISTS (SELECT 1 FROM books     WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM tv_shows  WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM movies    WHERE media_id = NEW.media_id)
        OR EXISTS (SELECT 1 FROM podcasts  WHERE media_id = NEW.media_id)
       ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Media item already has a row in another child table (one child table per media item)';
    END IF;
END//

DELIMITER ;
