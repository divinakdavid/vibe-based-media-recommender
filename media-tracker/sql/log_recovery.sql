-- log_recovery.sql
-- ACID (durability): a worked undo/redo recovery from a log, done by hand in SQL.
-- It follows the textbook undo/redo log <T, X, old, new>: after a crash, REDO what committed
-- transactions did (their changes may not have reached disk) and UNDO what uncommitted ones did
-- (their changes may have reached disk). InnoDB does the same from its own redo and undo logs;
-- this file shows the idea on four values so every step can be read.
--
-- Scenario. Items A=10, B=20, C=30, D=40.
--   T1  A: 10 -> 15, commits        T2  B: 20 -> 25, C: 30 -> 35, NEVER commits (crash first)
--   T3  D: 40 -> 45, commits
-- On disk at the crash: A=10 (T1's change was still in memory), B=25 (T2's change was flushed early),
-- C=30, D=40 (T3's change was still in memory).
-- Expected after recovery: A=15, B=20, C=30, D=45.
--
-- Own tables (wal_disk, wal_log); no media_tracker data is touched. Part of run_all.sql. Safe to run again.

USE media_tracker;

DROP PROCEDURE IF EXISTS wal_recover;
DROP TABLE IF EXISTS wal_log, wal_disk, wal_expected;

CREATE TABLE wal_disk     (item CHAR(1) PRIMARY KEY, val INT NOT NULL);
CREATE TABLE wal_expected (item CHAR(1) PRIMARY KEY, val INT NOT NULL);
CREATE TABLE wal_log (
    lsn  INT AUTO_INCREMENT PRIMARY KEY,
    txn  VARCHAR(3) NOT NULL,
    kind ENUM('START', 'UPDATE', 'COMMIT') NOT NULL,
    item CHAR(1) NULL, old_val INT NULL, new_val INT NULL);

-- The log, in the order it was written (write-ahead: each record is on disk before its change)
INSERT INTO wal_log (txn, kind, item, old_val, new_val) VALUES
    ('T1', 'START',  NULL, NULL, NULL),
    ('T1', 'UPDATE', 'A', 10, 15),
    ('T2', 'START',  NULL, NULL, NULL),
    ('T2', 'UPDATE', 'B', 20, 25),
    ('T1', 'COMMIT', NULL, NULL, NULL),
    ('T2', 'UPDATE', 'C', 30, 35),
    ('T3', 'START',  NULL, NULL, NULL),
    ('T3', 'UPDATE', 'D', 40, 45),
    ('T3', 'COMMIT', NULL, NULL, NULL);
-- CRASH here: no COMMIT for T2.

INSERT INTO wal_disk     VALUES ('A', 10), ('B', 25), ('C', 30), ('D', 40);   -- the disk at the crash
INSERT INTO wal_expected VALUES ('A', 15), ('B', 20), ('C', 30), ('D', 45);

SELECT 'Log at the crash' AS step, lsn, txn, kind, item, old_val, new_val FROM wal_log ORDER BY lsn;
SELECT 'Disk before recovery' AS step, item, val FROM wal_disk ORDER BY item;

DELIMITER //
CREATE PROCEDURE wal_recover()
BEGIN
    DECLARE done INT DEFAULT 0;
    DECLARE v_item CHAR(1); DECLARE v_old INT; DECLARE v_new INT;
    DECLARE c_redo CURSOR FOR
        SELECT item, new_val FROM wal_log
        WHERE kind = 'UPDATE' AND txn IN (SELECT txn FROM wal_log WHERE kind = 'COMMIT')
        ORDER BY lsn ASC;                       -- forwards, oldest first
    DECLARE c_undo CURSOR FOR
        SELECT item, old_val FROM wal_log
        WHERE kind = 'UPDATE' AND txn NOT IN (SELECT txn FROM wal_log WHERE kind = 'COMMIT')
        ORDER BY lsn DESC;                      -- backwards, newest first
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;

    -- Pass 1 (forwards): REDO every update of a transaction that committed: write the NEW value
    OPEN c_redo;
    redo_loop: LOOP
        FETCH c_redo INTO v_item, v_new;
        IF done THEN LEAVE redo_loop; END IF;
        UPDATE wal_disk SET val = v_new WHERE item = v_item;
    END LOOP;
    CLOSE c_redo;

    -- Pass 2 (backwards): UNDO every update of a transaction that did not commit: write the OLD value
    SET done = 0;
    OPEN c_undo;
    undo_loop: LOOP
        FETCH c_undo INTO v_item, v_old;
        IF done THEN LEAVE undo_loop; END IF;
        UPDATE wal_disk SET val = v_old WHERE item = v_item;
    END LOOP;
    CLOSE c_undo;
END//
DELIMITER ;

CALL wal_recover();

SELECT 'Disk after recovery' AS step, d.item, d.val AS recovered, e.val AS expected,
       IF(d.val = e.val, 'PASS', 'FAIL') AS result
FROM wal_disk AS d JOIN wal_expected AS e USING (item) ORDER BY d.item;
SELECT 'Recovered data matches expected rows' AS test,
       IF((SELECT COUNT(*) FROM wal_disk d JOIN wal_expected e USING (item, val)) = 4, 'PASS', 'FAIL') AS result;
