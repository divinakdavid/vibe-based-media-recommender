#!/usr/bin/env bash
# isolation_test.sh
# ACID (isolation): two sessions, run at READ COMMITTED and at REPEATABLE READ.
# Session A reads inside one transaction while session B changes the data. The script prints what A sees
# at each step at each level, and checks it against what each level promises.
#
#   step 1  A reads media 3's release_year and counts the media rows         (A's transaction starts)
#   step 2  B changes media 3's release_year to 1800, NOT committed.  A reads again   (dirty read?)
#   step 3  B commits.                                                A reads again   (non-repeatable read?)
#   step 4  B adds a new item with add_media() (commits).             A counts again  (phantom row?)
#   step 5  A commits, then reads again                                              (A now sees everything)
#
# It is a shell script, not SQL, because a SQL file cannot switch to another session partway through.
# It leaves the data as it found it (B's change is put back, the new item deleted).
#
# Run after run_all.sql (it needs add_media):
#     bash scripts/isolation_test.sh
# Asks once for the MySQL root password (Enter if none), or:  ROOT_PW='...' bash scripts/isolation_test.sh
# Exit status 0 when every check passes, 1 otherwise.

set -u
DB=media_tracker
ROOT_USER="${ROOT_USER:-root}"
if [ -z "${ROOT_PW+x}" ]; then
    read -r -s -p "MySQL password for ${ROOT_USER} (press Enter if none): " ROOT_PW
    echo
fi
export MYSQL_PWD="$ROOT_PW"
MYSQL=(mysql -u"$ROOT_USER" -N -B --unbuffered "$DB")

TMP=$(mktemp -d)
trap 'exec 3>&- 4>&- 2>/dev/null; kill $(jobs -p) 2>/dev/null; rm -rf "$TMP"' EXIT
mkfifo "$TMP/a.in" "$TMP/b.in"
"${MYSQL[@]}" < "$TMP/a.in" > "$TMP/a.out" 2>&1 &
"${MYSQL[@]}" < "$TMP/b.in" > "$TMP/b.out" 2>&1 &
exec 3> "$TMP/a.in" 4> "$TMP/b.in"

n=0
# send <A|B> <sql>  : send SQL to a session and wait until it has finished running it
send() {
    local fd=3 out="$TMP/a.out"
    [ "$1" = B ] && { fd=4; out="$TMP/b.out"; }
    n=$((n + 1))
    printf '%s\nSELECT "DONE%d";\n' "$2" "$n" >&$fd
    for _ in $(seq 1 100); do grep -aq "^DONE$n\$" "$out" && return; sleep 0.1; done
    echo "Timed out waiting for session $1 (is it blocked on a lock?)"; exit 1
}
# val <label> : the value that session A printed for a labelled read (last one)
val() { grep -a "^$1"$'\t' "$TMP/a.out" | tail -1 | cut -f2; }

ORIG=$("${MYSQL[@]}" -e "SELECT release_year FROM media WHERE media_id = 3")
FIRST_NEW=$("${MYSQL[@]}" -e "SELECT IFNULL(MAX(media_id),0)+1 FROM media")
declare -A R   # R[level,step] = what A saw
FAILS=0

for LEVEL in "READ COMMITTED" "REPEATABLE READ"; do
    L=${LEVEL// /_}
    T=$([ "$LEVEL" = "READ COMMITTED" ] && echo RC || echo RR)   # label prefix, so each level's reads are told apart
    send A "SET SESSION TRANSACTION ISOLATION LEVEL $LEVEL; START TRANSACTION;"
    send A "SELECT '${T}s1', release_year FROM media WHERE media_id = 3; SELECT '${T}c1', COUNT(*) FROM media;"
    send B "START TRANSACTION; UPDATE media SET release_year = 1800 WHERE media_id = 3;"
    send A "SELECT '${T}s2', release_year FROM media WHERE media_id = 3;"
    send B "COMMIT;"
    send A "SELECT '${T}s3', release_year FROM media WHERE media_id = 3;"
    send B "CALL add_media('podcast', 'Isolation Demo Podcast', 2020, 'x', 'Host', NULL, NULL, NULL, @id);"
    send A "SELECT '${T}c4', COUNT(*) FROM media;"
    send A "COMMIT; SELECT '${T}s5', release_year FROM media WHERE media_id = 3; SELECT '${T}c5', COUNT(*) FROM media;"
    R[$L,1]=$(val ${T}s1); R[$L,2]=$(val ${T}s2); R[$L,3]=$(val ${T}s3)
    R[$L,c1]=$(val ${T}c1); R[$L,c4]=$(val ${T}c4); R[$L,5]=$(val ${T}s5); R[$L,c5]=$(val ${T}c5)
    # put the data back for the next level
    send B "UPDATE media SET release_year = $ORIG WHERE media_id = 3; DELETE FROM media WHERE media_id >= $FIRST_NEW;"
done

RC=READ_COMMITTED; RR=REPEATABLE_READ
printf '\nWhat session A sees (media 3 starts at release_year %s; %s media rows)\n\n' "$ORIG" "${R[$RC,c1]}"
printf '| %-52s | %-16s | %-16s |\n' "Step" "READ COMMITTED" "REPEATABLE READ"
printf '|%s|%s|%s|\n' "$(printf -- '-%.0s' $(seq 1 54))" "$(printf -- '-%.0s' $(seq 1 18))" "$(printf -- '-%.0s' $(seq 1 18))"
row() { printf '| %-52s | %-16s | %-16s |\n' "$1" "$2" "$3"; }
row "1  first read of release_year"                          "${R[$RC,1]}"  "${R[$RR,1]}"
row "2  B changed it, not committed (dirty read?)"           "${R[$RC,2]}"  "${R[$RR,2]}"
row "3  B committed (same read again)"                       "${R[$RC,3]}"  "${R[$RR,3]}"
row "4  B added an item: row count (was ${R[$RC,c1]})"       "${R[$RC,c4]}" "${R[$RR,c4]}"
row "5  after A commits: release_year"                       "${R[$RC,5]}"  "${R[$RR,5]}"
row "5  after A commits: row count"                          "${R[$RC,c5]}" "${R[$RR,c5]}"

check() { # <name> <got> <expected>
    if [ "$2" = "$3" ]; then printf 'PASS  %s\n' "$1"; else printf 'FAIL  %s (got %s, expected %s)\n' "$1" "$2" "$3"; FAILS=$((FAILS+1)); fi
}
NEW=$((${R[$RC,c1]} + 1))
printf '\nChecks\n'
check "no dirty read at READ COMMITTED"            "${R[$RC,2]}" "$ORIG"
check "no dirty read at REPEATABLE READ"           "${R[$RR,2]}" "$ORIG"
check "READ COMMITTED: non-repeatable read (sees the committed 1800)" "${R[$RC,3]}" "1800"
check "REPEATABLE READ: same read repeats (still the original)"       "${R[$RR,3]}" "$ORIG"
check "READ COMMITTED: new row appears in the count"                  "${R[$RC,c4]}" "$NEW"
check "REPEATABLE READ: count unchanged (no phantom)"                 "${R[$RR,c4]}" "${R[$RR,c1]}"
check "REPEATABLE READ: after commit A sees the new data"             "${R[$RR,5]}/${R[$RR,c5]}" "1800/$NEW"
check "data restored" "$("${MYSQL[@]}" -e "SELECT release_year FROM media WHERE media_id = 3")" "$ORIG"
[ "$FAILS" -eq 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
[ "$FAILS" -eq 0 ]
