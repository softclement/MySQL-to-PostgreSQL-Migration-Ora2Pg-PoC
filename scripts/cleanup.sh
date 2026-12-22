#!/usr/bin/env bash
# remove everything this PoC created (run as the LAST step)
cd "$(dirname "$0")/.."
podman rm -f mysql-src pg-tgt ora2pg-poc
podman volume rm o2p_mysql o2p_pg
podman network rm o2pnet
podman rmi localhost/ora2pg-poc docker.io/library/mysql:26.10 \
  docker.io/library/postgres:19 docker.io/library/ubuntu:24.04
rm -rf out logs
echo "--- anything left?"
podman ps -a; podman volume ls; podman network ls
