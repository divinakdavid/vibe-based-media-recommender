-- indexes.sql
-- Indexes on the three columns our queries search by most:
--   idx_media_title          media.title          find an item by its title
--   idx_media_release_year   media.release_year   find items from a year or range of years
--   idx_tracks_media_status  tracks.media_status  find tracks with a status, such as 'dropped'
--
-- With an index, MySQL can jump straight to the matching rows instead of reading every row.
-- They are not UNIQUE, because two items can share a title (a book and its film).
--
-- run_all.sql runs this file. query_algorithms_tests.sql measures the speed-up (after load_10k.sql).

USE media_tracker;

CREATE INDEX idx_media_title         ON media  (title);
CREATE INDEX idx_media_release_year  ON media  (release_year);
CREATE INDEX idx_tracks_media_status ON tracks (media_status);
