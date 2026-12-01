# Security Docs

Control access with `GRANT` and `REVOKE`, give each account only the privileges it needs.
Files: `sql/security.sql` (builds it), `sql/security_tests.sh` (51 checks), `sql/security_cleanup.sql` (removes the accounts).

## Passing Criteria

`security_tests.sh` logs in as each account for real. Every goal has its own checks:

| Goal | Done when | Checks | Result |
|---|---|---|---|
| View hiding emails and password hashes, and a read-only account | `media_reader` reads the view and is refused with error **1142** on `users` | V1, R1-R7 | `users_public` has only `user_id`, `username`; `SELECT * FROM users` is refused; asking the view for `email` gives 1054; every write is refused |
| Privilege revocation | after `REVOKE`, the same read that worked before is refused | P1-P4 (C4 for a column privilege) | the read of `users_public` works, then `REVOKE SELECT`, then the very same read gives error 1142 (other grants untouched), then `GRANT` restores it |
| Write through a privileged view | an account with no table access can insert and delete through the view, each changing the base table by exactly 1 row, and a row that breaks the view's condition is refused | W1-W6, V5 | `tracking_app` cannot read `tracks`; `INSERT` through `finished_tracks` takes `tracks` from 3 to 4 rows, `DELETE` back to 3; a `'dropped'` row is refused with error **1369** |
| Group-feed view | returns the same rows as the existing group-recommendations query and exposes no email or password hash | V2, V3, R2 | `group_feed` and the *GROUP PICKS* query in `queries.sql` have 0 differences in either direction; no view has an `email` or `password_hash` column |

## The views

| View Name | What it is |
|---|---|
| `users_public` | `user_id` and `username` from `users` |
| `group_feed` | the rows of the *GROUP PICKS* query (group, creator's username, title, type); never an email |
| `finished_tracks` | the rows of `tracks` whose status is `'finished'`, `WITH CHECK OPTION`, simple enough to `INSERT` and `DELETE` through |

A view runs with the rights of its definer (`SQL SECURITY DEFINER`), here the administrator who ran `security.sql`.
So an account can use a view without holding any right on the table underneath. That is what keeps `users` closed.

## The five accounts

All are `@'localhost'` with a **demo password** (`Demo-Pass-2026!`) so the tests can log in; change it for anything real.

| Account | Privilege | May do | May not |
|---|---|---|---|
| `media_reader` | read-only | `SELECT` on `users_public`, `group_feed` and the other tables | read `users` (1142), write anything (1142) |
| `tracking_app` | write through a view | `SELECT`, `INSERT`, `DELETE` on `finished_tracks` only | touch any table (1142), `UPDATE` (1142), add a row that is not `'finished'` (1369) |
| `media_curator` | column-level privileges | read `review_tags(media_id, tag_id)`; `SELECT`, `INSERT` on `has_tag`; change `reviews.user_review` | see `review_tags.user_id` (1143), change another column (1143), delete (1142) |
| `media_lead` | `WITH GRANT OPTION` | read the catalogue and pass that on | grant a privilege it does not hold (1142) |
| `media_intern` | what `GRANT` and `REVOKE` do to passed-on privileges | nothing, until `media_lead` grants it something | anything, until granted |

The grants form a graph, an edge from the account that granted a privilege to the one that received it. The dotted edge
exists only while the test runs:

```mermaid
flowchart LR
    root["root (administrator)"] -->|"SELECT on the catalogue,<br/>WITH GRANT OPTION"| lead[media_lead]
    lead -.->|"SELECT on media<br/>(granted in the test)"| intern[media_intern]
    root -->|"SELECT on tables and views<br/>(never users)"| reader[media_reader]
    root -->|"SELECT, INSERT, DELETE<br/>on the view finished_tracks"| app[tracking_app]
    root -->|"column-level SELECT, INSERT, UPDATE"| curator[media_curator]
```

## Where MySQL differs from course content

- **No `REVOKE ... CASCADE` or `RESTRICT`**: both are syntax errors (1064).
- **MySQL does not remember who granted what**, so there is no grant graph to cascade along. After
  `REVOKE SELECT ON media FROM media_lead`, the lead is refused, **but `media_intern` still reads `media`**; the course mentions that
  `REVOKE ... CASCADE` would have removed it. To get that effect you revoke from every account in the chain yourself (test G7).
- **`REVOKE GRANT OPTION`** works as in the standard: the lead keeps `SELECT` but can no longer pass it on (test G8).
- **The lesson's `REFERENCES` privilege is not demonstrated here.**

## The error numbers the tests look for

| Error | Meaning | Seen when |
|---|---|---|
| 1142 | command denied on a table | a privilege that was never granted, or was revoked, is used; `users` is read |
| 1143 | command denied on a column | `media_curator` reads `review_tags.user_id` or updates a column it was not granted |
| 1054 | unknown column | `media_reader` asks `users_public` for `email` |
| 1369 | `CHECK OPTION` failed | `tracking_app` inserts a row that is not `'finished'` through the view |
| 1064 | syntax error | `REVOKE ... CASCADE` |

## Running and cleaning up

```bash
bash security_tests.sh                   # from media-tracker/sql, after run_all.sql; asks once for the root password
mysql -u root -p < security_cleanup.sql  # removes the five accounts (they belong to the server, not the database)
```

`security_tests.sh` re-runs `security.sql` first and last, so every grant and revoke it tries is undone, and it removes any
row it adds. It is a shell script because a SQL file cannot log in as another account partway through.

## Limits

- A view cannot know *which* user is asking, so `finished_tracks` lets `tracking_app` add a finished item for **any**
  `user_id`. Checking that the caller may do that belongs in the application; MySQL has no row-level security.
- `root` is unrestricted. A new table is not visible to any account until `security.sql` grants it by name.