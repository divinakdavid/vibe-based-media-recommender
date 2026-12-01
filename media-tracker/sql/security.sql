-- security.sql
-- Basic security: views that limit what can be seen or written, and five accounts with only the privileges they need. 
-- security_tests.sh logs in as each account and checks it.
--
-- Views run with the rights of their DEFINER (SQL SECURITY DEFINER, written out below). The
-- definer is the account running this file (root), so an account can read or write through a
-- view without any right on the table underneath. That is what keeps the users table closed.
--
-- Accounts are server-wide, not part of the media_tracker database, so dropping the database 
-- does not remove them: security_cleanup.sql does.
--
-- Run as an administrator (root), after the schema and seed data. Safe to run again: it also
-- resets any grant that security_tests.sh changed.

USE media_tracker;

-- =====================================================================
-- 1) Views
-- =====================================================================

-- The users table without email and password_hash.
CREATE OR REPLACE DEFINER = CURRENT_USER SQL SECURITY DEFINER VIEW users_public AS
SELECT user_id, username
FROM users;

-- The group feed: exactly the rows of the "GROUP PICKS" query in queries.sql (what each group
-- recommends and who created it). It needs the creator's username, never the email.
CREATE OR REPLACE DEFINER = CURRENT_USER SQL SECURITY DEFINER VIEW group_feed AS
SELECT g.group_name, creator.username AS created_by, m.title, m.media_type
FROM user_groups g
JOIN users creator     ON creator.user_id = g.creator_id
JOIN recommends r      ON r.group_id = g.group_id
JOIN media_with_type m ON m.media_id = r.media_id;

-- The rows of tracks whose status is 'finished'. It is simple enough for MySQL to INSERT and
-- DELETE through it (one table, no aggregates, every column without a default is in the view).
-- WITH CHECK OPTION refuses an INSERT or UPDATE that would create a row the view cannot show
-- (error 1369), so an account holding only this view can only ever add 'finished' rows.
CREATE OR REPLACE DEFINER = CURRENT_USER SQL SECURITY DEFINER VIEW finished_tracks AS
SELECT user_id, media_id, media_status
FROM tracks
WHERE media_status = 'finished'
WITH CHECK OPTION;

-- =====================================================================
-- 2) Accounts (the DEMO password is the same for all five)
-- =====================================================================
CREATE USER IF NOT EXISTS 'media_reader'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';
CREATE USER IF NOT EXISTS 'tracking_app'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';
CREATE USER IF NOT EXISTS 'media_curator'@'localhost' IDENTIFIED BY 'Demo-Pass-2026!';
CREATE USER IF NOT EXISTS 'media_lead'@'localhost'    IDENTIFIED BY 'Demo-Pass-2026!';
CREATE USER IF NOT EXISTS 'media_intern'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';
ALTER USER 'media_reader'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';   -- a re-run resets the password
ALTER USER 'tracking_app'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';
ALTER USER 'media_curator'@'localhost' IDENTIFIED BY 'Demo-Pass-2026!';
ALTER USER 'media_lead'@'localhost'    IDENTIFIED BY 'Demo-Pass-2026!';
ALTER USER 'media_intern'@'localhost'  IDENTIFIED BY 'Demo-Pass-2026!';

-- Start from nothing, so a re-run also undoes whatever was granted or revoked since.
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'media_reader'@'localhost';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'tracking_app'@'localhost';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'media_curator'@'localhost';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'media_lead'@'localhost';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'media_intern'@'localhost';

-- ---------------- media_reader: read-only, never the users table ----------------
GRANT SELECT ON media_tracker.users_public     TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.group_feed       TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.media_with_type  TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.media            TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.books            TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.tv_shows         TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.movies           TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.podcasts         TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.songs            TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.tv_episodes      TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.podcast_episodes TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.tag              TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.has_tag          TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.friends          TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.user_groups      TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.member_of        TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.tracks           TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.reviews          TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.review_tags      TO 'media_reader'@'localhost';
GRANT SELECT ON media_tracker.recommends       TO 'media_reader'@'localhost';

-- ---------------- tracking_app: write through ONE view, no table access ----------------
GRANT SELECT, INSERT, DELETE ON media_tracker.finished_tracks TO 'tracking_app'@'localhost';

-- ---------------- media_curator: column-level privileges ----------------
-- Job 1, promote vibes people used in reviews to vibes of the media item. In SQL:
--     INSERT INTO has_tag (media_id, tag_id)
--     SELECT r.media_id, r.tag_id FROM review_tags r
--     WHERE NOT EXISTS (SELECT 1 FROM has_tag h WHERE h.media_id = r.media_id AND h.tag_id = r.tag_id);
-- It needs exactly: INSERT on has_tag, SELECT on has_tag, SELECT on review_tags(media_id, tag_id).
-- Not user_id: the curator never sees which user wrote the review.
GRANT SELECT (media_id, tag_id) ON media_tracker.review_tags TO 'media_curator'@'localhost';
GRANT SELECT, INSERT           ON media_tracker.has_tag      TO 'media_curator'@'localhost';
-- Job 2, redact a review's text. UPDATE(user_review) is the only column it may change; it needs
-- SELECT on the key columns to find the row. It cannot delete a review or re-point it.
GRANT SELECT (user_id, media_id, user_review), UPDATE (user_review)
                               ON media_tracker.reviews      TO 'media_curator'@'localhost';

-- ---------------- media_lead: read the catalogue and pass that on ----------------
GRANT SELECT ON media_tracker.media_with_type  TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.media            TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.books            TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.tv_shows         TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.movies           TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.podcasts         TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.songs            TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.tv_episodes      TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.podcast_episodes TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.tag              TO 'media_lead'@'localhost' WITH GRANT OPTION;
GRANT SELECT ON media_tracker.has_tag          TO 'media_lead'@'localhost' WITH GRANT OPTION;

-- ---------------- media_intern: nothing yet ----------------
-- (media_lead grants it access in security_tests.sh, and the test takes it away again.)

-- What the reader may do: SELECT lines only, and nothing on users.
SHOW GRANTS FOR 'media_reader'@'localhost';
