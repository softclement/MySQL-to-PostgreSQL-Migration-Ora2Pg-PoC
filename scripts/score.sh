#!/usr/bin/env bash
# test every feature and print the result
set -u
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
pg -q -o /dev/null < sql/pg/scorecard.sql 2> logs/scorecard.err
# MySQL functions: compare the value returned by both databases
for v in $(my -N -B shopdb -e "SELECT table_name FROM information_schema.views WHERE table_schema='shopdb' AND table_name LIKE 'v\_fn\_%' ORDER BY 1"); do
  a=$(my -N -B shopdb -e "SELECT val FROM $v")
  if b=$(pg -At -v ON_ERROR_STOP=1 -c "SELECT val FROM shopdb.$v" 2>/dev/null); then
    [ "$a" = "$b" ] && r=AUTO || r="WRONG VALUE (mysql=$a pg=$b)"
  else r='NOT AUTO'; fi
  pg -q -c "INSERT INTO public.score(feature,result) VALUES ('Function ${v#v_fn_}', \$q\$$r\$q\$)"
done
pg -c "SELECT no, feature, result FROM public.score ORDER BY no" | tee logs/scorecard.txt
pg -c "SELECT split_part(result,' (',1) AS result, count(*) FROM public.score GROUP BY 1 ORDER BY 2 DESC" | tee logs/summary.txt

echo "--- row counts (table mysql postgres)" | tee logs/rowcounts.txt
for t in $(my -N -B shopdb -e "SELECT table_name FROM information_schema.tables WHERE table_schema='shopdb' AND table_type='BASE TABLE' ORDER BY 1"); do
  a=$(my -N -B shopdb -e "SELECT COUNT(*) FROM $t")
  b=$(pg -At -c "SELECT count(*) FROM shopdb.$t" 2>/dev/null || true)
  [ "$a" = "$b" ] && r=OK || r=MISMATCH
  echo "$t $a ${b:-missing} $r" | tee -a logs/rowcounts.txt
done
