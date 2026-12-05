-- ---------------- build ----------------
SOURCE setup.sql;
SOURCE drop_all.sql;
SOURCE schema_users_groups.sql;
SOURCE schema_media.sql;
SOURCE schema_activity.sql;
SOURCE checks.sql;
SOURCE triggers.sql;
SOURCE indexes.sql;
SOURCE recommend.sql;
SOURCE add_media.sql;
SOURCE seed_data.sql;
SOURCE security.sql;

-- ---------------- demos (each leaves the data as it found it) ----------------
SOURCE crud_operations.sql;
SOURCE queries.sql;
SOURCE alter_table.sql;
SOURCE sfw_queries.sql;
SOURCE sfw_tests.sql;
SOURCE grouping_queries.sql;
SOURCE grouping_queries_tests.sql;
SOURCE subquery_queries.sql;
SOURCE subquery_tests.sql;
SOURCE rewrite_queries.sql;
SOURCE advanced_queries.sql;
SOURCE advanced_tests.sql;
SOURCE constraint_tests.sql;
SOURCE recommend_tests.sql;
SOURCE add_media_tests.sql;
SOURCE log_recovery.sql;
SOURCE integrity_audit.sql;

-- Not run here because they need extra setup. See the README:
--   check_tests.sql      (statements that are meant to fail; needs mysql --force)
--   fk_tests.sql         (foreign key RESTRICT / CASCADE tests; needs mysql --force)
--   load_csv.sql         (needs local_infile switched on)
--   queries_stretch.sql  (optional advanced queries)
--   load_10k.sql         (adds 10,000 generated items; the tests above expect the small seed data)
--   query_algorithms_tests.sql  (indexes, EXPLAIN, pushdown; needs load_10k.sql first)
--   security_tests.sh  (logs in as each account; run from a terminal with bash security_tests.sh)
--   isolation_test.sh  (two sessions at READ COMMITTED and REPEATABLE READ; bash scripts/isolation_test.sh)
--   binlog_restore_test.sh  (backup + binary-log replay on a scratch database; bash scripts/binlog_restore_test.sh)