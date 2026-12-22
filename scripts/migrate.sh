#!/usr/bin/env bash
# 100% Ora2Pg: export, load, no hand-written PostgreSQL SQL
set -u
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
rm -rf out logs; mkdir -p out/schema out/data logs
pg -q -c "DROP SCHEMA IF EXISTS shopdb CASCADE" 2>/dev/null
T0=$(date +%s.%N)

echo ">> 1. export schema and code"
for t in TABLE PARTITION VIEW FUNCTION PROCEDURE TRIGGER GRANT; do
  o2p -c conf/schema.conf -t $t -b out/schema -o $t.sql > logs/export_$t.log 2>&1 || echo "   $t export failed"
done
T1=$(date +%s.%N)

load() { for f in "$@"; do n=$(basename "$f" .sql); pg < "out/schema/$f" > "logs/load_$n.log" 2>&1
         printf '   %-24s errors: %s\n' "$n" "$(grep -c 'ERROR:' "logs/load_$n.log")"; done; }

echo ">> 2. load tables";  load TABLE.sql PARTITION.sql
T2=$(date +%s.%N)
echo ">> 3. copy data"
o2p -c conf/data.conf -t COPY -b out/data -o data.sql -P 4 > logs/export_data.log 2>&1
for f in out/data/*_data.sql; do pg < "$f" >> logs/load_data.log 2>&1; done
echo "   data                     errors: $(grep -c 'ERROR:' logs/load_data.log)"
T3=$(date +%s.%N)
echo ">> 4. indexes, constraints, code"
cd out/schema; FILES=$(ls INDEXES_*.sql FTS_INDEXES_*.sql CONSTRAINTS_*.sql FKEYS_*.sql 2>/dev/null); cd ../..
load $FILES VIEW.sql FUNCTION.sql PROCEDURE.sql TRIGGER.sql GRANT.sql
T4=$(date +%s.%N)

el() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
echo "seconds: export=$(el $T0 $T1) tables=$(el $T1 $T2) data=$(el $T2 $T3) post=$(el $T3 $T4)" | tee logs/timing.txt
