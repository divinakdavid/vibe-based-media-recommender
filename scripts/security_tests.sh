#!/usr/bin/env bash
# security_tests.sh
# Tests for security.sql. It logs in as each of the five accounts and
# checks what each one can and cannot do, with the MySQL error number as the evidence.
# Tests:
#
#   1. view hiding emails and password hashes + read-only account:   V1, R1-R7   (error 1142 on users)
#   2. privilege revocation:                                         P1-P4, C4    (same read refused after REVOKE)
#   3. write through a privileged view:                              W1-W6, V5    (exactly 1 row; 1369 for a bad row)
#   4. group-feed view:                                              V2, V3, R2   (= the GROUP PICKS query, no email)
#
#   V  the views hide what they should and are what they claim to be
#   R  media_reader: reads the views and tables, REFUSED on users (1142), cannot write
#   P  REVOKE on media_reader: the same read that worked is refused, then GRANT restores it
#   W  tracking_app: no table access, but INSERT and DELETE through the finished_tracks view,
#      one row at a time; a row that breaks the view's condition is refused (1369)
#   C  media_curator: column-level privileges (the slides' SELECT(title, year) idea), the slides'
#      "which privileges do we need?" INSERT ... SELECT, and REVOKE on a column privilege
#   G  media_lead / media_intern: WITH GRANT OPTION, delegating, and what REVOKE does to what was
#      passed on. MySQL differs from the slides here, so these tests state what MySQL really does.
#
# It is a shell script, not SQL, because a SQL file cannot switch to another account partway
# through; the script has to log in as each account for real.
#
# Run it from anywhere, after run_all.sql (which runs security.sql):
#     bash security_tests.sh
# It asks once for the MySQL root password (just press Enter if root has none). To skip the prompt:
#     ROOT_PW='your password' bash security_tests.sh
# Optional settings: ROOT_USER (default root), DEMO_PW (the accounts' password, default as in
# security.sql). Exit status is 0 when every test passes, 1 otherwise.

set -u
cd "$(dirname "$0")" || exit 1
SQL_FILE="${SQL_FILE:-$(cd ../media-tracker/sql && pwd)/security.sql}"
[ -f "$SQL_FILE" ] || { echo "Cannot find security.sql at $SQL_FILE"; exit 1; }
DB=media_tracker
ROOT_USER="${ROOT_USER:-root}"
DEMO_PW="${DEMO_PW:-Demo-Pass-2026!}"

if [ -z "${ROOT_PW+x}" ]; then
    read -r -s -p "MySQL password for ${ROOT_USER} (press Enter if none): " ROOT_PW
    echo
fi

# admin <mysql args>      runs as root
# as <account> <args>     runs as one of the demo accounts (no default database: every table is
#                         written as media_tracker.<table>, so a missing right shows as error 1142)
# Both print the result, or MySQL's error text if there was one. (A client "Warning" line is
# filtered out so it cannot be mistaken for a result.)
admin() { MYSQL_PWD="$ROOT_PW" mysql -u "$ROOT_USER" -N -B "$@" 2>&1 | grep -v '^mysql: \[Warning\]'; }
as()    { local acct="$1"; shift; MYSQL_PWD="$DEMO_PW" mysql -u "$acct" -N -B "$@" 2>&1 | grep -v '^mysql: \[Warning\]'; }
count() { admin -e "SELECT COUNT(*) FROM $DB.$1"; }

PASSED=0
FAILED=0
report() {   # report <PASS|FAIL> <name> <detail>
    if [ "$1" = "PASS" ]; then PASSED=$((PASSED + 1)); else FAILED=$((FAILED + 1)); fi
    printf '%-5s %-56s %s\n' "$1" "$2" "$3"
}
short_error() { printf '%s' "$1" | head -1 | sed -E 's/^ERROR [0-9]+ \([0-9A-Z]+\)( at line [0-9]+)?: //' | cut -c1-58; }
expect_error() {   # expect_error <name> <error number> <output>
    if printf '%s' "$3" | grep -q "ERROR $2"; then
        report PASS "$1" "error $2: $(short_error "$3")"
    else
        report FAIL "$1" "expected error $2, got: $(printf '%s' "$3" | head -1 | cut -c1-70)"
    fi
}
expect_eq() {      # expect_eq <name> <expected> <actual> [detail]
    if [ "$2" = "$3" ]; then report PASS "$1" "${4:-$3}"; else report FAIL "$1" "expected '$2', got '$3'"; fi
}
section() { echo; echo "== $1"; }

echo "security_tests.sh: database $DB (accounts media_reader, tracking_app, media_curator, media_lead, media_intern)"

# ---- known starting point: re-run security.sql ----
out=$(admin < "$SQL_FILE" 2>&1 >/dev/null | grep -i error | head -1)
if [ -n "$out" ]; then
    echo "Could not run security.sql as $ROOT_USER: $out"
    echo "Build the database first (run_all.sql) and check the root password."
    exit 1
fi

# ======================================================================
section "V. The views"
# ======================================================================
cols=$(admin -e "SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='$DB' AND TABLE_NAME='users_public'")
expect_eq "V1 users_public shows only user_id, username" "user_id,username" "$cols"

cols=$(admin -e "SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='$DB' AND TABLE_NAME='group_feed'")
hidden=$(admin -e "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='$DB' AND TABLE_NAME IN ('users_public','group_feed','finished_tracks') AND COLUMN_NAME IN ('email','password_hash')")
expect_eq "V2 no email / password_hash column in any view" "0" "$hidden" "group_feed columns: $cols"

# group_feed returns the same rows as the GROUP PICKS query in queries.sql (checked in both directions)
picks="SELECT g.group_name, creator.username AS created_by, m.title, m.media_type FROM $DB.user_groups g JOIN $DB.users creator ON creator.user_id = g.creator_id JOIN $DB.recommends r ON r.group_id = g.group_id JOIN $DB.media_with_type m ON m.media_id = r.media_id"
only_query=$(admin -e "SELECT COUNT(*) FROM ($picks) q WHERE NOT EXISTS (SELECT 1 FROM $DB.group_feed f WHERE f.group_name = q.group_name AND f.created_by = q.created_by AND f.title = q.title AND f.media_type = q.media_type)")
only_view=$(admin -e "SELECT COUNT(*) FROM $DB.group_feed f WHERE NOT EXISTS (SELECT 1 FROM ($picks) q WHERE f.group_name = q.group_name AND f.created_by = q.created_by AND f.title = q.title AND f.media_type = q.media_type)")
n_view=$(count group_feed); n_query=$(admin -e "SELECT COUNT(*) FROM ($picks) q")
if [ "$only_query" = "0" ] && [ "$only_view" = "0" ] && [ "$n_view" = "$n_query" ] && [ "$n_view" -gt 0 ]; then
    report PASS "V3 group_feed = the GROUP PICKS query" "$n_view rows each, 0 differences either way"
else
    report FAIL "V3 group_feed = the GROUP PICKS query" "view $n_view rows, query $n_query rows, only-in-query $only_query, only-in-view $only_view"
fi

props=$(admin -e "SELECT GROUP_CONCAT(CONCAT(TABLE_NAME,':',SECURITY_TYPE) ORDER BY TABLE_NAME SEPARATOR ' ') FROM information_schema.VIEWS WHERE TABLE_SCHEMA='$DB' AND TABLE_NAME IN ('users_public','group_feed','finished_tracks')")
expect_eq "V4 the 3 views run with the definer's rights" "finished_tracks:DEFINER group_feed:DEFINER users_public:DEFINER" "$props"

opt=$(admin -e "SELECT CONCAT(IS_UPDATABLE,'/',CHECK_OPTION) FROM information_schema.VIEWS WHERE TABLE_SCHEMA='$DB' AND TABLE_NAME='finished_tracks'")
expect_eq "V5 finished_tracks is updatable WITH CHECK OPTION" "YES/CASCADED" "$opt"

# ======================================================================
section "R. media_reader: read-only, never the users table"
# ======================================================================
total=$(count users)
expect_eq "R1 reads users_public (every user)"      "$total"        "$(as media_reader -e "SELECT COUNT(*) FROM $DB.users_public")" "$total rows"
expect_eq "R2 reads group_feed"                     "$(count group_feed)" "$(as media_reader -e "SELECT COUNT(*) FROM $DB.group_feed")"
expect_eq "R3 reads the media table"                "$(count media)" "$(as media_reader -e "SELECT COUNT(*) FROM $DB.media")"
expect_error "R4 SELECT on users is refused"         1142 "$(as media_reader -e "SELECT * FROM $DB.users")"
expect_error "R5 users_public has no email column"   1054 "$(as media_reader -e "SELECT email FROM $DB.users_public")"
expect_error "R6 INSERT is refused"                  1142 "$(as media_reader -e "INSERT INTO $DB.tag (name) VALUES ('zz write test')")"
expect_error "R6 UPDATE is refused"                  1142 "$(as media_reader -e "UPDATE $DB.media SET title = title WHERE media_id = 1")"
expect_error "R6 DELETE is refused"                  1142 "$(as media_reader -e "DELETE FROM $DB.tag WHERE name = 'zz write test'")"
admin -e "DELETE FROM $DB.tag WHERE name = 'zz write test'" > /dev/null    # only matters if a write was wrongly allowed
grants=$(admin -e "SHOW GRANTS FOR 'media_reader'@'localhost'")
bad=$(printf '%s\n' "$grants" | grep -cE 'INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|ALL PRIVILEGES|WITH GRANT OPTION')
on_users=$(printf '%s\n' "$grants" | grep -c '`users`')
if [ "$bad" = "0" ] && [ "$on_users" = "0" ]; then
    report PASS "R7 grants are SELECT only, none on users" "$(printf '%s\n' "$grants" | grep -c 'GRANT SELECT ON') SELECT grants"
else
    report FAIL "R7 grants are SELECT only, none on users" "write-type grants: $bad, grants on users: $on_users"
fi

# ======================================================================
section "P. REVOKE: after it, the same read that worked before is refused"
# ======================================================================
read_view="SELECT COUNT(*) FROM $DB.users_public"
expect_eq "P1 before REVOKE: media_reader reads users_public" "$total" "$(as media_reader -e "$read_view")" "$total rows"
admin -e "REVOKE SELECT ON $DB.users_public FROM 'media_reader'@'localhost'" > /dev/null
expect_error "P2 after REVOKE: the very same read is refused"  1142 "$(as media_reader -e "$read_view")"
expect_eq "P3 ... and its other grants are untouched" "$(count media)" "$(as media_reader -e "SELECT COUNT(*) FROM $DB.media")" "media still readable"
admin -e "GRANT SELECT ON $DB.users_public TO 'media_reader'@'localhost'" > /dev/null
expect_eq "P4 after GRANT again: the read works again" "$total" "$(as media_reader -e "$read_view")" "$total rows"

# ======================================================================
section "W. tracking_app: writes through ONE view and has no table access"
# ======================================================================
base=$(count tracks)
expect_error "W1 no access to the tracks table"      1142 "$(as tracking_app -e "SELECT COUNT(*) FROM $DB.tracks")"
expect_error "W1 no access to the users table"       1142 "$(as tracking_app -e "SELECT COUNT(*) FROM $DB.users")"

out=$(as tracking_app -e "INSERT INTO $DB.finished_tracks VALUES (2, 1, 'finished')")
now=$(count tracks)
if [ -z "$out" ] && [ "$now" = "$((base + 1))" ]; then
    report PASS "W2 INSERT through the view adds exactly 1 row" "tracks $base -> $now"
else
    report FAIL "W2 INSERT through the view adds exactly 1 row" "output '$out', tracks $base -> $now"
fi

out=$(as tracking_app -e "INSERT INTO $DB.finished_tracks VALUES (3, 1, 'dropped')")
expect_error "W3 a row that breaks the view's condition" 1369 "$out"
expect_eq "W3 ... and the table did not change" "$now" "$(count tracks)"

out=$(as tracking_app -e "DELETE FROM $DB.finished_tracks WHERE user_id = 2 AND media_id = 1; SELECT ROW_COUNT()")
after=$(count tracks)
if [ "$out" = "1" ] && [ "$after" = "$base" ]; then
    report PASS "W4 DELETE through the view removes exactly 1 row" "tracks $now -> $after"
else
    report FAIL "W4 DELETE through the view removes exactly 1 row" "output '$out', tracks $now -> $after"
fi

# a row the view cannot see (status is not 'finished') cannot be deleted through it
inv=$(admin -e "SELECT CONCAT(user_id, ' ', media_id) FROM $DB.tracks WHERE media_status <> 'finished' LIMIT 1")
u=${inv% *}; m=${inv#* }
out=$(as tracking_app -e "DELETE FROM $DB.finished_tracks WHERE user_id = $u AND media_id = $m; SELECT ROW_COUNT()")
expect_eq "W5 a row outside the view cannot be deleted" "0|$base" "$out|$(count tracks)" "0 rows deleted, tracks still $base"
expect_error "W6 UPDATE was never granted"              1142 "$(as tracking_app -e "UPDATE $DB.finished_tracks SET media_status = 'finished' WHERE user_id = 1")"

# ======================================================================
section "C. media_curator: column-level privileges, and REVOKE on one"
# ======================================================================
expect_error "C1 SELECT * on review_tags (a column is not granted)" 1143 "$(as media_curator -e "SELECT * FROM $DB.review_tags")"
expect_error "C1 SELECT user_id on review_tags"                      1143 "$(as media_curator -e "SELECT user_id FROM $DB.review_tags")"
expect_eq "C1 SELECT media_id, tag_id works" "$(count review_tags)" "$(as media_curator -e "SELECT COUNT(*) FROM (SELECT media_id, tag_id FROM $DB.review_tags) x")" "granted columns only"

orig=$(admin -e "SELECT user_review FROM $DB.reviews WHERE user_id = 1 AND media_id = 1")
out=$(as media_curator -e "UPDATE $DB.reviews SET user_review = '[redacted]' WHERE user_id = 1 AND media_id = 1; SELECT ROW_COUNT()")
now_text=$(admin -e "SELECT user_review FROM $DB.reviews WHERE user_id = 1 AND media_id = 1")
admin -e "UPDATE $DB.reviews SET user_review = '$orig' WHERE user_id = 1 AND media_id = 1" > /dev/null
if [ "$out" = "1" ] && [ "$now_text" = "[redacted]" ]; then report PASS "C2 UPDATE(user_review) works" "1 row changed"; else report FAIL "C2 UPDATE(user_review) works" "output '$out', text '$now_text'"; fi
expect_error "C2 UPDATE of any other column is refused" 1143 "$(as media_curator -e "UPDATE $DB.reviews SET media_id = 2 WHERE user_id = 1 AND media_id = 1")"
expect_error "C2 DELETE was never granted"              1142 "$(as media_curator -e "DELETE FROM $DB.reviews WHERE user_id = 1")"

# The slides' exercise: which privileges does this statement need? Promote review tags to media tags.
promote="INSERT INTO $DB.has_tag (media_id, tag_id) SELECT r.media_id, r.tag_id FROM $DB.review_tags r WHERE NOT EXISTS (SELECT 1 FROM $DB.has_tag h WHERE h.media_id = r.media_id AND h.tag_id = r.tag_id)"
admin -e "INSERT INTO $DB.review_tags VALUES (1, 1, 3)" > /dev/null          # a review tag the media item does not have yet
before=$(count has_tag)
out=$(as media_curator -e "$promote; SELECT ROW_COUNT()")
now=$(count has_tag)
if [ "$out" = "1" ] && [ "$now" = "$((before + 1))" ]; then
    report PASS "C3 INSERT ... SELECT works with exactly those privileges" "has_tag $before -> $now"
else
    report FAIL "C3 INSERT ... SELECT works with exactly those privileges" "output '$out', has_tag $before -> $now"
fi
admin -e "DELETE FROM $DB.has_tag WHERE media_id = 1 AND tag_id = 3" > /dev/null

# Revocation of a column privilege: the same read and the same INSERT ... SELECT are refused
expect_eq "C4 before REVOKE: the read works" "1" "$(as media_curator -e "SELECT COUNT(*) FROM (SELECT media_id, tag_id FROM $DB.review_tags WHERE tag_id = 3) x")"
admin -e "REVOKE SELECT (media_id, tag_id) ON $DB.review_tags FROM 'media_curator'@'localhost'" > /dev/null
expect_error "C4 after REVOKE: the same read is refused"        1142 "$(as media_curator -e "SELECT media_id, tag_id FROM $DB.review_tags")"
before=$(count has_tag)
expect_error "C4 after REVOKE: the same INSERT ... SELECT is refused" 1142 "$(as media_curator -e "$promote")"
expect_eq "C4 ... and has_tag did not change" "$before" "$(count has_tag)"
admin -e "GRANT SELECT (media_id, tag_id) ON $DB.review_tags TO 'media_curator'@'localhost'" > /dev/null
out=$(as media_curator -e "$promote; SELECT ROW_COUNT()")
if [ "$out" = "1" ]; then report PASS "C4 re-GRANT: it works again" "1 row inserted"; else report FAIL "C4 re-GRANT: it works again" "output '$out'"; fi
admin -e "DELETE FROM $DB.has_tag WHERE media_id = 1 AND tag_id = 3; DELETE FROM $DB.review_tags WHERE user_id = 1 AND media_id = 1 AND tag_id = 3" > /dev/null

# ======================================================================
section "G. WITH GRANT OPTION and REVOKE (media_lead -> media_intern)"
# ======================================================================
media_n=$(count media)
expect_eq "G1 media_lead reads the catalogue" "$media_n" "$(as media_lead -e "SELECT COUNT(*) FROM $DB.media")"
expect_error "G1 media_intern starts with no access" 1142 "$(as media_intern -e "SELECT COUNT(*) FROM $DB.media")"

out=$(as media_lead -e "GRANT SELECT ON $DB.media TO 'media_intern'@'localhost'")
expect_eq "G2 media_lead delegates SELECT on media" "$media_n" "$(as media_intern -e "SELECT COUNT(*) FROM $DB.media")" "media_intern now reads $media_n rows"

expect_error "G3 cannot grant what it does not hold (users)"   1142 "$(as media_lead -e "GRANT SELECT ON $DB.users TO 'media_intern'@'localhost'")"
expect_error "G3 cannot grant what it does not hold (INSERT)"  1142 "$(as media_lead -e "GRANT INSERT ON $DB.media TO 'media_intern'@'localhost'")"
expect_error "G4 media_intern cannot delegate (no grant option)" 1142 "$(as media_intern -e "GRANT SELECT ON $DB.media TO 'media_reader'@'localhost'")"

# The slides: REVOKE ... CASCADE also removes what the revoked user passed on. MySQL does not track
# who granted what, so it does NOT do that.
admin -e "REVOKE SELECT ON $DB.media FROM 'media_lead'@'localhost'" > /dev/null
expect_error "G5 after REVOKE, media_lead is refused" 1142 "$(as media_lead -e "SELECT COUNT(*) FROM $DB.media")"
expect_eq "G5 MySQL does NOT cascade: media_intern still reads" "$media_n" "$(as media_intern -e "SELECT COUNT(*) FROM $DB.media")" "(the slides' REVOKE ... CASCADE would have removed it)"

expect_error "G6 REVOKE ... CASCADE is not MySQL syntax"  1064 "$(admin -e "REVOKE SELECT ON $DB.media FROM 'media_intern'@'localhost' CASCADE")"
expect_error "G6 REVOKE ... RESTRICT is not MySQL syntax" 1064 "$(admin -e "REVOKE SELECT ON $DB.media FROM 'media_intern'@'localhost' RESTRICT")"

admin -e "REVOKE SELECT ON $DB.media FROM 'media_intern'@'localhost'" > /dev/null
expect_error "G7 revoking from media_intern by hand removes it" 1142 "$(as media_intern -e "SELECT COUNT(*) FROM $DB.media")"

# REVOKE GRANT OPTION takes away only the right to pass the privilege on
admin -e "GRANT SELECT ON $DB.media TO 'media_lead'@'localhost' WITH GRANT OPTION; REVOKE GRANT OPTION ON $DB.media FROM 'media_lead'@'localhost'" > /dev/null
expect_eq "G8 REVOKE GRANT OPTION: media_lead still reads" "$media_n" "$(as media_lead -e "SELECT COUNT(*) FROM $DB.media")"
expect_error "G8 ... but can no longer delegate"           1142 "$(as media_lead -e "GRANT SELECT ON $DB.media TO 'media_intern'@'localhost'")"

# ---- put every grant back the way security.sql defines it ----
admin < "$SQL_FILE" > /dev/null
echo
echo "------------------------------------------------------------------------------------"
echo "$PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
