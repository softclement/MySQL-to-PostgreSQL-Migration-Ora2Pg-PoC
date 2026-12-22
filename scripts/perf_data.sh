#!/usr/bin/env bash
# how fast is data migration?   usage: ./scripts/perf_data.sh 1000000
set -u
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
ROWS=${1:-100000}; rm -rf out/perf; mkdir -p out/perf logs   # Ora2Pg will not overwrite old data files
my <<SQL
DROP DATABASE IF EXISTS perfdb; CREATE DATABASE perfdb; USE perfdb;
CREATE TABLE sales (id INT PRIMARY KEY, cust INT, item VARCHAR(40), amt DECIMAL(10,2), sold DATETIME);
SET SESSION cte_max_recursion_depth = $ROWS;
INSERT INTO sales
WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n < $ROWS)
SELECT n, n%1000, CONCAT('item-', n%500), (n%10000)/100, '2026-01-01' + INTERVAL n SECOND FROM s;
SQL
pg -q -c "DROP SCHEMA IF EXISTS perfdb CASCADE" 2>/dev/null
o2p -c conf/perf.conf -t TABLE -b out/perf -o table.sql > logs/perf_ddl.log 2>&1
pg -q < out/perf/table.sql >> logs/perf_ddl.log 2>&1
now() { date +%s.%N; }
report() { # method start
  n=$(pg -At -c "SELECT count(*) FROM perfdb.sales")
  awk -v m="$1" -v r="$ROWS" -v n="$n" -v a="$2" -v b="$(now)" 'BEGIN{printf "%s,%d,%d,%.1f,%d\n", m, r, n, b-a, n/(b-a)}' | tee -a logs/perf_data.csv
}
[ -f logs/perf_data.csv ] || echo "method,source_rows,target_rows,seconds,rows_per_sec" > logs/perf_data.csv
head -1 logs/perf_data.csv

s=$(now)   # A. file: export, then load (safe for any text)
o2p -c conf/perf.conf -t COPY -b out/perf -o data.sql > logs/perf_file.log 2>&1
for f in out/perf/*sales*data.sql; do pg -q < "$f" >> logs/perf_file.log 2>&1; done
report file "$s"

for opt in "-j 1" "-j 4" "-J 4 -j 2"; do   # B. direct COPY (plain ASCII data only)
  pg -q -c "TRUNCATE perfdb.sales"
  s=$(now); o2p -c conf/perf_direct.conf -t COPY $opt > "logs/perf_direct.log" 2>&1
  report "direct ${opt// /}" "$s"
done
