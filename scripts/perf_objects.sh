#!/usr/bin/env bash
# how long does object migration take?   usage: ./scripts/perf_objects.sh 100
set -u
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
N=${1:-100}; mkdir -p out/perf logs
{ echo "DROP DATABASE IF EXISTS perfdb; CREATE DATABASE perfdb; USE perfdb;"
  for i in $(seq 1 "$N"); do
    echo "CREATE TABLE t$i (id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(50), amt DECIMAL(10,2), created DATETIME, KEY ix_t${i}_name (name));"
    echo "CREATE VIEW v$i AS SELECT id, IFNULL(name,'-') AS name FROM t$i;"
    echo "CREATE FUNCTION f$i(p INT) RETURNS INT DETERMINISTIC RETURN p + $i;"
    echo "CREATE TRIGGER trg$i BEFORE INSERT ON t$i FOR EACH ROW SET NEW.created = NOW();"
  done; } | my
pg -q -c "DROP SCHEMA IF EXISTS perfdb CASCADE" 2>/dev/null
now() { date +%s.%N; }; el() { awk -v a="$1" -v b="$(now)" 'BEGIN{printf "%.1f", b-a}'; }
echo "type,export_sec,load_sec,errors" | tee logs/perf_objects_$N.csv
for t in TABLE VIEW FUNCTION TRIGGER; do
  rm -rf out/perf/$t; mkdir -p out/perf/$t
  s=$(now); o2p -c conf/perf.conf -t $t -b out/perf/$t -o $t.sql > logs/perf_$t.log 2>&1; ex=$(el $s)
  # send everything through ONE psql session, so we time PostgreSQL and not "podman exec"
  s=$(now)
  for f in out/perf/$t/$t.sql out/perf/$t/*_$t.sql; do
    [ -f "$f" ] && sed '/^\\i /d' "$f"
  done | pg -q > logs/perf_load_$t.log 2>&1   # master file first (tables before indexes)
  echo "$t,$ex,$(el $s),$(grep -c 'ERROR:' logs/perf_load_$t.log)" | tee -a logs/perf_objects_$N.csv
done
pg -At -c "SELECT 'created: tables=' || (SELECT count(*) FROM pg_tables WHERE schemaname='perfdb') || ' views=' || (SELECT count(*) FROM pg_views WHERE schemaname='perfdb') || ' functions=' || (SELECT count(*) FROM pg_proc WHERE pronamespace='perfdb'::regnamespace AND proname ~ '^f[0-9]')"
