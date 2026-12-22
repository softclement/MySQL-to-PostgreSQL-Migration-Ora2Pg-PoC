# MySQL → PostgreSQL migration PoC with Ora2Pg (100% automatic)

**Goal:** let Ora2Pg migrate everything it can, with **no hand-written PostgreSQL SQL**, and record what it cannot.

- Source: MySQL 26.10 · Target: PostgreSQL 19 · Tool: Ora2Pg v25.0
- Platform: WSL2 Ubuntu + rootless Podman

## Index
1. [How it works](#1-how-it-works)
2. [Folder](#2-folder)
3. [Step 1: Setup](#3-step-1-setup)
4. [Step 2: Create the MySQL source](#4-step-2-create-the-mysql-source)
5. [Step 3: Migrate](#5-step-3-migrate)
6. [Step 4: Check the result](#6-step-4-check-the-result)
7. [What migrates and what does not](#7-what-migrates-and-what-does-not)
8. [Performance test](#8-performance-test)
9. [Troubleshooting](#9-troubleshooting)
10. [Cheat sheet](#10-cheat-sheet)
11. [Last step: Clean-up](#11-last-step-clean-up)

## 1. How it works

```mermaid
flowchart LR
  M[(MySQL 26.10)] -->|read| O[Ora2Pg]
  O -->|SQL and data files| F[out folder]
  F -->|psql| P[(PostgreSQL 19)]
  P --> S[Scorecard]
```

Load order: tables → partitions → data → indexes and constraints → views, functions, procedures, triggers.

Words used in the results:

| Result | Meaning |
|---|---|
| AUTO | Ora2Pg did it by default (common settings only) |
| CONFIG | Needed a setting in `conf/`, no PostgreSQL code written |
| PARTIAL | Migrated, but behaves differently |
| NOT AUTO | Missing, fails to load, or fails when run |
| WRONG VALUE | Runs without error but gives a different answer |

## 2. Folder

| Path | What is inside |
|---|---|
| `env.sh` | Passwords and three shortcuts: `my`, `pg`, `o2p` |
| `conf/` | Ora2Pg settings: schema, data, performance |
| `sql/mysql/` | Sample objects, one feature each |
| `sql/pg/scorecard.sql` | Tests only. It does not fix anything |
| `scripts/` | One script per step |
| `out/`, `logs/` | Created by the scripts. Keep as evidence |

## 3. Step 1: Setup

```bash
sudo apt-get update && sudo apt-get install -y podman uidmap unzip
```

Unzip the project and go into it (add the path to your download, for example `/mnt/c/Users/<you>/Downloads/`). Run every later command from this folder.

```bash
unzip ora2pg-mysql-poc.zip -d ~ && cd ~/ora2pg-mysql-poc
```

```bash
./scripts/setup.sh
```

Expected last line: `READY`

## 4. Step 2: Create the MySQL source

```bash
./scripts/source.sh
```

Check that Ora2Pg can reach MySQL. This works only after the database exists.

```bash
source env.sh
o2p -c conf/schema.conf -t SHOW_VERSION
```

Expected: the MySQL version (26.10.0).

Optional: ask Ora2Pg to estimate the effort before migrating.

```bash
o2p -c conf/schema.conf -t SHOW_REPORT --estimate_cost
```

## 5. Step 3: Migrate

```bash
./scripts/migrate.sh
```

- Errors are **expected**. They are the findings of this PoC.
- The last line shows the time taken by each stage.
- Read any error with `grep ERROR logs/load_VIEW.log`.

## 6. Step 4: Check the result

```bash
./scripts/score.sh
```

- Prints one line per feature, a summary, and row counts.
- Only `zz_gen_text` should show `MISMATCH`.
- **Important:** procedures load with no error even when broken. Only calling them shows the problem.

## 7. What migrates and what does not

**Confirmed** on host `ubuntu-1` (22-Dec-2026): MySQL 26.10, PostgreSQL 19, Ora2Pg v25.0, Podman.

Totals: **35 AUTO, 4 CONFIG, 5 PARTIAL, 20 NOT AUTO, 1 WRONG VALUE** (65 tests).

Ora2Pg's own assessment: level B-5, about 3 person-days. It is an estimate; the scorecard shows what really works.

### 7.1 Works

| Area | AUTO |
|---|---|
| Tables | Columns, defaults, comments, generated numeric columns |
| Types | ENUM, TINYINT(1) as smallint, BINARY/BLOB, BIT, YEAR, DATETIME(6), zero date → NULL |
| Sequences | AUTO_INCREMENT becomes serial with the correct next value |
| Constraints | Primary, unique, check, foreign key with cascade |
| Indexes | Composite, descending, spatial |
| Partitions | RANGE rows, LIST rows |
| Code | Join views, simple functions, simple procedures, OUT parameter, BEFORE and AFTER triggers |
| Other | `ON UPDATE CURRENT_TIMESTAMP` (becomes a trigger) |

| CONFIG item | Setting used |
|---|---|
| JSON → jsonb | `DATA_TYPE` |
| TIME over 24 hours → interval | `MODIFY_TYPE` (list each column) |
| POINT data | `REPLACE_QUERY` (list each table) |
| Unicode and emoji | `SET NAMES utf8mb4` + export data to files |

### 7.2 Partial

| Feature | What changes |
|---|---|
| SET | Becomes `text`; allowed values are not enforced |
| UNSIGNED | Wider type; negative values are accepted |
| Prefix index | Indexes the whole column |
| FULLTEXT | GIN index is created; application queries must change |
| HASH partitions | Data is correct, but rows sit in different partitions |

### 7.3 Not possible automatically

"Manual option" is for information only. This PoC does not apply it.

| Object or feature | What happens | Manual option |
|---|---|---|
| Generated column with a string literal | Broken quoting; the table is not created, and later tables in the same file are lost | Create the column by hand |
| Case-insensitive collation | Search becomes case-sensitive | ICU nondeterministic collation or `citext` |
| Functional index | MySQL backticks remain | Rewrite the index |
| RANGE COLUMNS / LIST COLUMNS primary key | Partition column listed twice, key fails | Add the key by hand |
| View `WITH CHECK OPTION` | Silently dropped | Recreate the view |
| Procedure with HANDLER / SIGNAL | Broken code | PL/pgSQL `EXCEPTION` and `RAISE` |
| Procedure with cursor handler | Loop never ends | `FOR r IN SELECT ... LOOP` |
| `LAST_INSERT_ID()` | Function does not exist | `INSERT ... RETURNING` |
| Procedure returning rows | Fails when called | `RETURNS TABLE` function |
| Events | Not exported | cron or pg_cron |
| Users, roles, grants | Empty output | `CREATE ROLE` and `GRANT` |

### 7.4 MySQL functions (tested inside views)

| Result | Functions |
|---|---|
| AUTO | `IFNULL`, `IF`, `CONCAT`, `CONCAT_WS`, `DATEDIFF`, `FIND_IN_SET`, `FROM_UNIXTIME`, `UNIX_TIMESTAMP`, `GROUP_CONCAT`, `LOCATE` |
| NOT AUTO | `DATE_FORMAT`, `DATE_ADD`, `FORMAT`, `ISNULL`, `JSON_EXTRACT`, `->>`, `LPAD` on a number, `REGEXP`, `SUBSTRING_INDEX` |
| WRONG VALUE | `STR_TO_DATE` (22-12-2026 became 2026-12-01) |

A view that uses a NOT AUTO function is not created.

### 7.5 Not tested

- `VECTOR` type and JSON duality views (no handling for `VECTOR` found in the Ora2Pg code).
- Other features new in MySQL 26.10.
- To test one: add it to `sql/mysql/`, add a `chk` line in `scorecard.sql`, run steps 2 to 4 again.

## 8. Performance test

### 8.1 Object migration

The number is how many tables, views, functions and triggers of **each** type are created.

```bash
./scripts/perf_objects.sh 100
```

```bash
./scripts/perf_objects.sh 500
```

### 8.2 Data volume migration

The number is the row count. The script compares four methods.

```bash
./scripts/perf_data.sh 100000
```

```bash
./scripts/perf_data.sh 1000000
```

| Method | Meaning |
|---|---|
| `file` | Export to a file, then load. Safe for all data |
| `direct-j1`, `direct-j4` | Stream into PostgreSQL with 1 or 4 writers |
| `direct-J4-j2` | 4 readers and 2 writers |

Always check `target_rows` equals `source_rows`. A fast run with 0 rows is a failure.

### 8.3 Results (ubuntu-1, 22-Dec-2026)

| Objects of each type | Export: tables / views / functions / triggers (s) | Load: tables / functions / triggers (s) |
|---|---|---|
| 100 | 1.4 / 0.8 / 0.8 / 0.8 | 2.1 / 0.5 / 0.6 |
| 500 | 2.4 / 0.9 / 1.9 / 2.1 | 3.8 / 1.0 / 1.5 |

View load time: **run again**. The first run (47.3 s and 239.6 s) mostly timed one `podman exec` per view file.

| Rows | file (s) | direct-j1 (s) | direct-j4 (s) | direct-J4-j2 (s) |
|---|---|---|---|---|
| 100,000 | 2.9 | 2.5 | 2.7 | 2.0 |
| 1,000,000 | 14.6 | 15.5 | 15.1 | 7.2


## 9. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Wide character in subroutine entry` | Direct COPY of non-ASCII data | Use the file method (`migrate.sh` does) |
| Emoji shows as `?` | MySQL session not utf8mb4 | Keep `SET NAMES utf8mb4` in the conf |
| `role "shopdb" does not exist` | Ora2Pg sets schema owner to the schema name | Keep `FORCE_OWNER postgres` |
| Loading stops at first error | Generated files set `ON_ERROR_STOP ON` | Keep `STOP_ON_ERROR 0` |
| Many tables missing, few errors | An unclosed quote swallowed the file | `grep -n "_utf8mb4" out/schema/TABLE.sql` |
| Partition constraint violated during COPY | MySQL and PostgreSQL hash differently | Keep `DISABLE_PARTITION 1` in `data.conf` |
| Old data loaded again | Ora2Pg does not overwrite data files | Delete `out/` first (the scripts do) |
| Cannot log in to MySQL from Ora2Pg | Authentication or TLS | Check password and `mysql_ssl=1` in the conf |

## 10. Cheat sheet

| Task | Command |
|---|---|
| MySQL prompt query | `my shopdb -e "SHOW TABLES"` |
| PostgreSQL query | `pg -c "\dt shopdb.*"` |
| List tables Ora2Pg sees | `o2p -c conf/schema.conf -t SHOW_TABLE` |
| Export one object type | `o2p -c conf/schema.conf -t VIEW -b out/schema -o VIEW.sql` |
| One table's data | add `-a customers` to a `-t COPY` command |

## 11. Last step: Clean-up

Copy your evidence first.

```bash
cp -r logs ~/ora2pg-poc-evidence
```

This removes containers, volumes, network, images, `out/` and `logs/`.

```bash
./scripts/cleanup.sh
```

Skip the `podman rmi` line in the script if other PoCs use these images.

Remove the project folder.

```bash
cd ~ && rm -rf ~/ora2pg-mysql-poc
```
