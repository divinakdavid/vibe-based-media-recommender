

USE media_tracker;

SET FOREIGN_KEY_CHECKS = 0;   -- lets us drop the tables in any order

DROP PROCEDURE IF EXISTS add_media;
DROP PROCEDURE IF EXISTS wal_recover;
DROP TABLE IF EXISTS wal_log, wal_disk, wal_expected;
DROP PROCEDURE IF EXISTS recommend_media;
DROP PROCEDURE IF EXISTS score_recommendations;

DROP VIEW IF EXISTS finished_tracks;
DROP VIEW IF EXISTS group_feed;
DROP VIEW IF EXISTS users_public;
DROP VIEW IF EXISTS media_with_type;

DROP TABLE IF EXISTS
    recommends, member_of, user_groups, friends, review_tags, reviews,
    tracks, has_tag, tag, podcast_episodes, tv_episodes, songs, podcasts, movies, tv_shows,
    books, media, users;

SET FOREIGN_KEY_CHECKS = 1;