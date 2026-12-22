#!/usr/bin/env bash
# create the MySQL sample database
set -eu
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
for f in sql/mysql/0*.sql; do echo ">> $f"; my < "$f"; done
