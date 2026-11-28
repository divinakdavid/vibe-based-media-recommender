USE media_tracker;

-- ---------------- users ----------------
ALTER TABLE users ADD CONSTRAINT chk_username_len
    CHECK (CHAR_LENGTH(TRIM(username)) >= 3);

-- Email shape: something@something.something, with no spaces and only one @.
ALTER TABLE users ADD CONSTRAINT chk_email
    CHECK (email LIKE '%_@_%._%'
           AND email NOT LIKE '% %'
           AND email NOT LIKE '%@%@%');

ALTER TABLE users ADD CONSTRAINT chk_password_hash_len
    CHECK (CHAR_LENGTH(password_hash) >= 20);     -- a real bcrypt hash is 60 characters

-- ---------------- friends ----------------
ALTER TABLE friends ADD CONSTRAINT chk_no_self_follow
    CHECK (follower_id <> followed_id);

-- ---------------- user_groups ----------------
ALTER TABLE user_groups ADD CONSTRAINT chk_group_name_not_blank
    CHECK (CHAR_LENGTH(TRIM(group_name)) >= 1);

-- ---------------- media ----------------
ALTER TABLE media ADD CONSTRAINT chk_title_not_blank
    CHECK (CHAR_LENGTH(TRIM(title)) >= 1);

ALTER TABLE media ADD CONSTRAINT chk_release_year
    CHECK (release_year BETWEEN 1400 AND 2100);

-- ---------------- media children ----------------
ALTER TABLE books ADD CONSTRAINT chk_page_count
    CHECK (page_count > 0);

-- An ISBN has 10 or 13 characters (digits only, no hyphens).
ALTER TABLE books ADD CONSTRAINT chk_isbn_length
    CHECK (CHAR_LENGTH(isbn) IN (10, 13));

ALTER TABLE movies ADD CONSTRAINT chk_movie_duration CHECK (duration_minutes > 0);
ALTER TABLE songs  ADD CONSTRAINT chk_song_duration  CHECK (duration_minutes > 0);

-- ---------------- episodes (weak entity sets) ----------------
ALTER TABLE tv_episodes ADD CONSTRAINT chk_tv_episode_numbers
    CHECK (season_number > 0 AND episode_number > 0);
ALTER TABLE tv_episodes ADD CONSTRAINT chk_tv_episode_title
    CHECK (CHAR_LENGTH(TRIM(title)) >= 1);
ALTER TABLE tv_episodes ADD CONSTRAINT chk_tv_episode_duration
    CHECK (duration_minutes > 0);

ALTER TABLE podcast_episodes ADD CONSTRAINT chk_podcast_episode_number
    CHECK (episode_number > 0);
ALTER TABLE podcast_episodes ADD CONSTRAINT chk_podcast_episode_title
    CHECK (CHAR_LENGTH(TRIM(title)) >= 1);
ALTER TABLE podcast_episodes ADD CONSTRAINT chk_podcast_episode_duration
    CHECK (duration_minutes > 0);

-- ---------------- tag ----------------
ALTER TABLE tag ADD CONSTRAINT chk_tag_not_blank
    CHECK (CHAR_LENGTH(TRIM(name)) >= 1);

-- ---------------- tracks / reviews ----------------
ALTER TABLE tracks ADD CONSTRAINT chk_media_status
    CHECK (media_status IN ('want_to_consume', 'in_progress', 'finished', 'dropped'));

ALTER TABLE reviews ADD CONSTRAINT chk_review_not_blank
    CHECK (CHAR_LENGTH(TRIM(user_review)) >= 1);

-- =======================================================================================================
-- Improvements to CHECK constraints in Final Submission
-- 7 more CHECK constraints (each one is tested in constraint_tests.sql and must be refused on a bad row).
-- A CHECK passes when its condition is TRUE or UNKNOWN, so a NULL in a nullable column
-- (an unknown ISBN, an unknown duration) is accepted; only a known bad value is refused.
-- =======================================================================================================

-- ---------------- users ----------------
-- Usernames are letters, digits, underscore, dot and hyphen only: no spaces, no symbols,
-- so a username is safe to show in a URL or a group feed.
ALTER TABLE users ADD CONSTRAINT chk_username_chars
    CHECK (username REGEXP '^[a-zA-Z0-9][a-zA-Z0-9._-]{1,18}[a-zA-Z0-9]$');

-- ---------------- books ----------------
-- chk_isbn_length only counted characters. This also makes them digits ("97814000317AB" had 13).
ALTER TABLE books ADD CONSTRAINT chk_isbn_digits
    CHECK (isbn REGEXP '^([0-9]{9}[0-9Xx]|97[89][0-9]{10})$');

-- ---------------- tag ----------------
-- One spelling per vibe: lower case, no spaces at either end. The UNIQUE index on name ignores
-- case, so it would not stop "Cozy" and "cozy " from being stored as look-alikes; comparing
-- the bytes (CAST ... AS BINARY) does.
ALTER TABLE tag ADD CONSTRAINT chk_tag_lowercase
    CHECK (CAST(name AS BINARY) = CAST(LOWER(TRIM(name)) AS BINARY));

-- ---------------- sanity ceilings on durations (in minutes) ----------------
-- The existing checks only say "greater than 0". These catch the typical typo of entering
-- seconds as minutes (a 3-minute song entered as 180).
ALTER TABLE movies ADD CONSTRAINT chk_movie_duration_max
    CHECK (duration_minutes <= 600);
ALTER TABLE songs ADD CONSTRAINT chk_song_duration_max
    CHECK (duration_minutes <= 120);
ALTER TABLE tv_episodes ADD CONSTRAINT chk_tv_episode_duration_max
    CHECK (duration_minutes <= 600);
ALTER TABLE podcast_episodes ADD CONSTRAINT chk_podcast_episode_duration_max
    CHECK (duration_minutes <= 600);