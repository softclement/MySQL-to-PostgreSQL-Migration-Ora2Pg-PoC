export MY_PWD=Mysql2026 PG_PWD=Pg2026
my()  { podman exec -i -e MYSQL_PWD="$MY_PWD" mysql-src mysql -uroot --default-character-set=utf8mb4 "$@"; }
pg()  { podman exec -i pg-tgt psql -U postgres -d pocdb -X "$@"; }
o2p() { podman exec -i ora2pg-poc ora2pg "$@"; }
