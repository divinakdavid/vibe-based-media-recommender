#!/usr/bin/env bash
# binlog_restore_test.sh
# ACID (durability): point-in-time recovery from the binary log.
# A backup (mysqldump) alone loses everything committed after it. The binary log has those changes, so:
#   restore the backup, then replay the binary log from the backup's position up to just before the mistake.
#
#   1  make a small scratch database durability_demo (3 rows) and back it up with mysqldump
#   2  commit more work after the backup (2 inserts, 1 update): these exist ONLY in the binary log
#   3  save what the table should look like, note the binary-log position, then DROP the database (the mistake)
#   4  restore the backup               -> the work from step 2 is missing
#   5  replay the binary log, backup position -> position before the DROP   -> the work is back
#   6  compare the recovered rows with the rows saved in step 3
#
# Uses a scratch database, so media_tracker is not touched. Needs the binary log on (the MySQL 8.0
# default; the script checks) and the mysqldump and mysqlbinlog programs.
#     bash scripts/binlog_restore_test.sh
# Asks once for the MySQL root password (Enter if none), or:  ROOT_PW='...' bash scripts/binlog_restore_test.sh
# Exit status 0 when the recovered rows match, 1 otherwise.

set -u
ROOT_USER="${ROOT_USER:-root}"
if [ -z "${ROOT_PW+x}" ]; then
    read -r -s -p "MySQL password for ${ROOT_USER} (press Enter if none): " ROOT_PW
    echo
fi
export MYSQL_PWD="$ROOT_PW"
q() { mysql -u"$ROOT_USER" -N -B "$@"; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

[ "$(q -e 'SELECT @@log_bin')" = "1" ] || { echo "The binary log is off (log_bin=0): nothing to replay."; exit 1; }
for p in mysqldump mysqlbinlog; do command -v $p >/dev/null || { echo "$p not found"; exit 1; }; done
pos() { q -e 'SHOW MASTER STATUS' | cut -f1,2; }     # binary-log file and position right now

echo "1  create durability_demo (3 rows) and back it up"
q -e "DROP DATABASE IF EXISTS durability_demo; CREATE DATABASE durability_demo;
      CREATE TABLE durability_demo.items (id INT PRIMARY KEY, name VARCHAR(30), status VARCHAR(10));
      INSERT INTO durability_demo.items VALUES (1,'The Secret History','finished'),(2,'Twin Peaks','watching'),(3,'Serial','want');
      FLUSH LOGS;"   # FLUSH LOGS starts a fresh binary-log file, so the log starts at the backup
mysqldump -u"$ROOT_USER" --databases durability_demo --single-transaction > "$TMP/backup.sql"
read -r BIN_FILE START_POS < <(pos | tr '\t' ' ')
echo "   backup taken at binary log $BIN_FILE, position $START_POS"

echo "2  commit more work after the backup (only the binary log has it)"
q -e "INSERT INTO durability_demo.items VALUES (4,'Knives Out','finished');
      INSERT INTO durability_demo.items VALUES (5,'Clair de Lune','want');
      UPDATE durability_demo.items SET status = 'finished' WHERE id = 2;"

echo "3  save the expected rows, note the position, then the mistake: DROP DATABASE"
q -e "SELECT id, name, status FROM durability_demo.items ORDER BY id" > "$TMP/expected.txt"
read -r BIN_FILE2 STOP_POS < <(pos | tr '\t' ' ')
q -e "DROP DATABASE durability_demo"
echo "   stop position = $STOP_POS (just before the DROP)"

echo "4  restore the backup only"
mysql -u"$ROOT_USER" < "$TMP/backup.sql"
q -e "SELECT id, name, status FROM durability_demo.items ORDER BY id" > "$TMP/after_backup.txt"
echo "   rows after restoring the backup: $(wc -l < "$TMP/after_backup.txt") (the 3 from the backup; the post-backup work is missing)"

echo "5  replay the binary log from $START_POS to $STOP_POS"
mysqlbinlog -u"$ROOT_USER" --read-from-remote-server --database=durability_demo \
    --start-position="$START_POS" --stop-position="$STOP_POS" "$BIN_FILE" | mysql -u"$ROOT_USER"

echo "6  compare with the saved rows"
q -e "SELECT id, name, status FROM durability_demo.items ORDER BY id" > "$TMP/recovered.txt"
printf '\n| %-3s | %-20s | %-9s |\n' id name status
while IFS=$'\t' read -r i n s; do printf '| %-3s | %-20s | %-9s |\n' "$i" "$n" "$s"; done < "$TMP/recovered.txt"
echo
STATUS=1
if diff -q "$TMP/expected.txt" "$TMP/recovered.txt" >/dev/null && [ "$(wc -l < "$TMP/after_backup.txt")" -eq 3 ]; then
    echo "PASS  backup alone gave 3 rows; with the binary-log replay all $(wc -l < "$TMP/recovered.txt") expected rows are back"; STATUS=0
else
    echo "FAIL  recovered rows differ from the expected rows"; diff "$TMP/expected.txt" "$TMP/recovered.txt"
fi
q -e "DROP DATABASE IF EXISTS durability_demo"
exit $STATUS
