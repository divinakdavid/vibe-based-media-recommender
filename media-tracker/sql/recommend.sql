-- recommend.sql
-- Ranked recommendations: pick an item and get media of OTHER types that share its vibes.
--
--     CALL recommend_media('grace', 2, 5);      -- username, picked media_id, how many to show
--
-- WHICH ITEMS: at least one shared vibe, a different type, and not tracked by the user.
--
-- SCORE (0 to 100) = 60 x shared vibes / the picked item's vibes
--                  + 25 x followed people who FINISHED it / people the user follows
--                  + 15 x the user's groups that recommend it / groups the user is in
-- Following nobody, or being in no group, gives 0 for that part. The weights are a judgement call.
--
-- TIES: for equal scores, the closer match wins (vibe_focus = shared vibes / the item's OWN vibes).
-- Items equal on both share a rank, and are listed by title, then media_id.
--
-- Two procedures:
--   score_recommendations(username, media_id)     fills the temporary table recommendations
--   recommend_media(username, media_id, limit)    calls it, then shows the top rows
-- They run with the caller's own rights (SQL SECURITY INVOKER), so they give no extra access.
--
-- Part of run_all.sql. Changes no stored data. Safe to run again.

USE media_tracker;

DROP PROCEDURE IF EXISTS recommend_media;
DROP PROCEDURE IF EXISTS score_recommendations;

DELIMITER //

-- ---------------------------------------------------------------------
-- 1) Score and rank every matching item
-- ---------------------------------------------------------------------
CREATE PROCEDURE score_recommendations(IN p_username VARCHAR(50), IN p_media_id INT)
    SQL SECURITY INVOKER
BEGIN
    DECLARE v_user_id       INT;
    DECLARE v_picked_type   VARCHAR(10);
    DECLARE v_picked_vibes  INT;
    DECLARE v_followed      INT;
    DECLARE v_groups        INT;

    -- Dropped first, so that a refused call cannot leave an old list behind
    DROP TEMPORARY TABLE IF EXISTS recommendations;

    -- Check the input
    SET v_user_id = (SELECT user_id FROM users WHERE username = p_username);
    IF v_user_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown username';
    END IF;

    SET v_picked_type = (SELECT media_type FROM media_with_type WHERE media_id = p_media_id);
    IF v_picked_type IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unknown media item, or it has no type';
    END IF;

    -- The totals that the score divides by
    SET v_picked_vibes = (SELECT COUNT(*) FROM has_tag   WHERE media_id    = p_media_id);
    SET v_followed     = (SELECT COUNT(*) FROM friends   WHERE follower_id = v_user_id);
    SET v_groups       = (SELECT COUNT(*) FROM member_of WHERE user_id     = v_user_id);

    -- Each count has its own step. Joining the raw rows together instead would multiply them
    -- (2 friends x 3 groups = 6 rows) and inflate the scores.
    CREATE TEMPORARY TABLE recommendations
    WITH vibe_matches AS (       -- items that share a vibe with the picked item
             SELECT h.media_id,
                    COUNT(*) AS shared_count,
                    GROUP_CONCAT(t.name ORDER BY t.name SEPARATOR ', ') AS shared_vibes
             FROM has_tag picked
             JOIN has_tag h ON h.tag_id = picked.tag_id
             JOIN tag t     ON t.tag_id = h.tag_id
             WHERE picked.media_id = p_media_id
             GROUP BY h.media_id),
         friend_counts AS (      -- how many followed people finished each item
             SELECT t.media_id, COUNT(*) AS n
             FROM friends f
             JOIN tracks t ON t.user_id = f.followed_id
             WHERE f.follower_id = v_user_id AND t.media_status = 'finished'
             GROUP BY t.media_id),
         group_counts AS (       -- how many of the user's groups recommend each item
             SELECT r.media_id, COUNT(*) AS n
             FROM member_of mo
             JOIN recommends r ON r.group_id = mo.group_id
             WHERE mo.user_id = v_user_id
             GROUP BY r.media_id),
         scored AS (             -- LEFT JOIN keeps items with no boost; GREATEST avoids dividing by 0
             SELECT m.media_id, m.title, m.media_type, v.shared_vibes,
                    COALESCE(fc.n, 0) AS friends_finished,
                    COALESCE(gc.n, 0) AS groups_recommending,
                    ROUND(60 * v.shared_count      / v_picked_vibes
                        + 25 * COALESCE(fc.n, 0)   / GREATEST(v_followed, 1)
                        + 15 * COALESCE(gc.n, 0)   / GREATEST(v_groups, 1), 2) AS score,
                    v.shared_count / (SELECT COUNT(*)
                                      FROM has_tag own
                                      WHERE own.media_id = m.media_id) AS vibe_focus
             FROM vibe_matches v
             JOIN media_with_type m     ON m.media_id  = v.media_id
             LEFT JOIN friend_counts fc ON fc.media_id = m.media_id
             LEFT JOIN group_counts gc  ON gc.media_id = m.media_id
             WHERE m.media_type <> v_picked_type       -- so never the picked item itself
               AND NOT EXISTS (SELECT 1
                               FROM tracks mine
                               WHERE mine.user_id = v_user_id AND mine.media_id = m.media_id))
    SELECT RANK() OVER (ORDER BY score DESC, vibe_focus DESC) AS rank_no, scored.*
    FROM scored;
END//

-- ---------------------------------------------------------------------
-- 2) Show the top rows
-- ---------------------------------------------------------------------
CREATE PROCEDURE recommend_media(IN p_username VARCHAR(50), IN p_media_id INT, IN p_limit INT)
    SQL SECURITY INVOKER
BEGIN
    IF p_limit IS NULL OR p_limit < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The limit must be at least 1';
    END IF;

    CALL score_recommendations(p_username, p_media_id);

    SELECT rank_no, title, media_type, score, shared_vibes, friends_finished, groups_recommending
    FROM recommendations
    ORDER BY rank_no, title, media_id
    LIMIT p_limit;
END//

DELIMITER ;
