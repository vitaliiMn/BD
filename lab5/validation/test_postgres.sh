#!/usr/bin/env bash
# Optional independent source test: provide path to PostgreSQL 16 binaries as argument.
set -Eeuo pipefail
P="$(realpath "$1")"
B="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d "$B/validation/test.XXXXXXXX")"
export PGHOST=127.0.0.1 PGPORT=55436 PGUSER=postgres PGDATABASE=shop PGCLIENTENCODING=UTF8
cleanup() { "$P/pg_ctl" -D "$T/data" -m fast stop >/dev/null 2>&1 || true; rm -rf "$T"; }
trap cleanup EXIT
"$P/initdb" -D "$T/data" -U postgres -A trust --encoding=UTF8 --locale=C >/dev/null
"$P/pg_ctl" -D "$T/data" -l "$T/server.log" -o "-h 127.0.0.1 -k '' -p $PGPORT -c timezone=UTC -c shared_buffers=32MB" start
"$P/createdb" shop
q() { "$P/psql" -X -v ON_ERROR_STOP=1 "$@"; }
sig="SELECT concat_ws('|', count(*), sum(quantity), (sum(quantity * unit_price) * 100)::bigint) FROM app.orders WHERE status = 'paid';"
q -c 'SELECT version();'
q -f "$B/postgres-init/01_init.sql"
q -c 'SELECT status, count(*) AS orders_cnt, sum(quantity) AS items_sold, sum(quantity * unit_price) AS revenue FROM app.orders GROUP BY status ORDER BY status;'
q -c "SELECT has_table_privilege('clickhouse_reader','app.orders','SELECT') AS can_read, has_table_privilege('clickhouse_reader','app.orders','INSERT') AS can_insert;"
test "$(q -qAt -c "$sig")" = '7|10|24400000'
q -c "SELECT p.category, count(*) AS orders_cnt, sum(o.quantity) AS items_sold, sum(o.quantity * o.unit_price) AS revenue FROM app.orders o JOIN app.products p USING(product_id) WHERE status = 'paid' GROUP BY p.category ORDER BY p.category;"
q -f "$B/sql/01_new_order.sql"
q -c "SELECT count(*) AS orders_cnt, sum(quantity) AS items_sold, sum(quantity * unit_price) AS revenue FROM app.orders WHERE status='paid';"
q -c "SELECT p.category, count(*) AS orders_cnt, sum(o.quantity) AS items_sold, sum(o.quantity * o.unit_price) AS revenue FROM app.orders o JOIN app.products p USING(product_id) WHERE status='paid' AND ordered_at::date='2026-01-16' GROUP BY p.category;"
test "$(q -qAt -c "$sig")" = '8|12|25500000'
echo 'PostgreSQL source test passed. ClickHouse and Docker not tested here.'
