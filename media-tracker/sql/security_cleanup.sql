-- security_cleanup.sql
-- Removes the five accounts that security.sql creates. Accounts belong to the whole MySQL server,
-- not to the media_tracker database, so dropping the database (drop_all.sql) leaves them behind.
-- The views go with drop_all.sql.
-- Run as an administrator:  mysql -u root -p < security_cleanup.sql
DROP USER IF EXISTS 'media_reader'@'localhost';
DROP USER IF EXISTS 'tracking_app'@'localhost';
DROP USER IF EXISTS 'media_curator'@'localhost';
DROP USER IF EXISTS 'media_lead'@'localhost';
DROP USER IF EXISTS 'media_intern'@'localhost';
-- (the next three and the scratch database exist only if you ran the muskan / divina / grace version)
DROP USER IF EXISTS 'muskan'@'localhost';
DROP USER IF EXISTS 'divina'@'localhost';
DROP USER IF EXISTS 'grace'@'localhost';
DROP DATABASE IF EXISTS media_tracker_scratch;