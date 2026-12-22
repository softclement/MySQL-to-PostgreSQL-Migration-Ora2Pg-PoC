#!/usr/bin/env bash
# start MySQL, PostgreSQL and Ora2Pg containers
set -eu
cd "$(dirname "$0")/.."; source "${ENV_FILE:-./env.sh}"
podman network create o2pnet
podman run -d --name mysql-src --network o2pnet -e MYSQL_ROOT_PASSWORD="$MY_PWD" \
  -v o2p_mysql:/var/lib/mysql docker.io/library/mysql:26.10
podman run -d --name pg-tgt --network o2pnet -e POSTGRES_PASSWORD="$PG_PWD" \
  -e POSTGRES_DB=pocdb -v o2p_pg:/var/lib/postgresql docker.io/library/postgres:19
podman build -t ora2pg-poc ora2pg
podman run -d --name ora2pg-poc --network o2pnet -v "$PWD:/work:Z" ora2pg-poc
# TCP check: the images' temporary init servers do not listen on TCP
until podman exec -e MYSQL_PWD="$MY_PWD" mysql-src mysqladmin ping -h127.0.0.1 -uroot --silent; do sleep 3; done
until podman exec pg-tgt pg_isready -h 127.0.0.1 -U postgres; do sleep 3; done
echo "READY"
