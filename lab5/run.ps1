param([switch]$NoPause)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force logs,screenshots | Out-Null
$script:log = "logs/run-$(Get-Date -Format 'yyyyMMdd-HHmmss').txt"

function Show-Line([string]$line) {
    Write-Host $line
    Add-Content -Path $script:log -Value $line -Encoding UTF8
}
function Docker-Run {
    $cmd = @($args)
    Show-Line ("PS> docker " + ($cmd -join ' '))
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & docker @cmd 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    foreach ($line in $output) { Show-Line ($line.ToString()) }
    if ($code -ne 0) { throw "Docker command failed (exit $code)" }
}
function PG([string]$sql) {
    Docker-Run compose exec -T -e PGCLIENTENCODING=UTF8 postgres psql -X -U postgres -d shop -v ON_ERROR_STOP=1 -c $sql
}
function CH([string]$sql) {
    Docker-Run compose exec -T clickhouse clickhouse-client --format PrettyCompact --query $sql
}
function CH-File([string]$file) {
    Docker-Run compose exec -T clickhouse sh -c "clickhouse-client --multiquery --echo < /lab/$file"
}
function Scalar([string]$service,[string]$sql) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ($service -eq 'postgres') {
            $result = & docker compose exec -T postgres psql -X -qAt -U postgres -d shop -v ON_ERROR_STOP=1 -c $sql 2>&1
        } else {
            $result = & docker compose exec -T clickhouse clickhouse-client --format TSVRaw --query $sql 2>&1
        }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    if ($code -ne 0) { throw ($result -join " ") }
    return (($result -join "").Trim())
}
function Require([bool]$ok,[string]$message) {
    if (-not $ok) { throw $message }
}
function Begin-Step([int]$n,[string]$title) {
    if (-not $NoPause) { Clear-Host }
    Show-Line ("===== STEP {0:D2}: {1} =====" -f $n,$title)
}
function End-Step([int]$n) {
    Show-Line ("STEP {0:D2}: OK" -f $n)
    if (-not $NoPause) {
        Read-Host ("Save screenshot {0:D2}.png in screenshots, then press Enter" -f $n) | Out-Null
    }
}
$pgTotals = "SELECT count(*) AS orders_cnt, sum(quantity) AS items_sold, sum(quantity * unit_price) AS revenue FROM app.orders WHERE status = 'paid';"
$chTotals = 'SELECT sum(orders_cnt) AS orders_cnt, sum(items_sold) AS items_sold, sum(revenue) AS revenue FROM analytics.mart_daily_category FINAL;'
$pgSig = "SELECT concat_ws('|', count(*), sum(quantity), (sum(quantity * unit_price) * 100)::bigint) FROM app.orders WHERE status = 'paid';"
$chSig = "SELECT concat(toString(sum(orders_cnt)), '|', toString(sum(items_sold)), '|', toString(toInt64(sum(revenue) * 100))) FROM analytics.mart_daily_category FINAL;"
$fact = "SELECT count() AS fact_rows, countIf(status = 'paid') AS paid_rows FROM analytics.fact_orders FINAL;"
$factSig = "SELECT concat(toString(count()), '|', toString(countIf(status = 'paid'))) FROM analytics.fact_orders FINAL;"
$daily = 'SELECT order_date, category, orders_cnt, items_sold, revenue FROM analytics.mart_daily_category FINAL'
$categories = 'SELECT category, sum(orders_cnt) AS orders_cnt, sum(items_sold) AS items_sold, sum(revenue) AS revenue FROM analytics.mart_daily_category FINAL GROUP BY category ORDER BY category;'

Begin-Step 1 'Start PostgreSQL and ClickHouse'
Docker-Run compose up -d --wait --wait-timeout 180
Docker-Run compose ps
Docker-Run compose version
Docker-Run info --format '{{.OSType}}/{{.Architecture}}'
PG 'SELECT version();'
CH 'SELECT version(), currentDatabase();'
Require ((Scalar postgres 'SELECT count(*) FROM app.orders;') -eq '8') 'Source is not fresh. See README before restarting.'
Require ((Scalar clickhouse "SELECT count() FROM system.tables WHERE database = 'analytics' AND name IN ('fact_orders','mart_daily_category');") -eq '0') 'Local tables already exist. See README before restarting.'
End-Step 1

Begin-Step 2 'Source aggregates and read-only role'
PG 'SELECT status, count(*) AS orders_cnt, sum(quantity) AS items_sold, sum(quantity * unit_price) AS revenue FROM app.orders GROUP BY status ORDER BY status;'
PG "SELECT has_table_privilege('clickhouse_reader','app.orders','SELECT') AS can_read, has_table_privilege('clickhouse_reader','app.orders','INSERT') AS can_insert;"
Require ((Scalar postgres $pgSig) -eq '7|10|24400000') 'Initial source totals differ.'
Require ((Scalar postgres "SELECT has_table_privilege('clickhouse_reader','app.orders','SELECT') AND NOT has_table_privilege('clickhouse_reader','app.orders','INSERT');") -eq 't') 'Unexpected role rights.'
End-Step 2

Begin-Step 3 'PostgreSQL Engine definitions and remote read'
CH-File '01_engine_and_mart.sql'
CH 'SHOW CREATE TABLE analytics.pg_products;'
CH 'SHOW CREATE TABLE analytics.pg_orders;'
CH 'SELECT count() AS remote_orders FROM analytics.pg_orders;'
CH 'SELECT * FROM analytics.pg_products ORDER BY product_id;'
CH 'SELECT o.order_id, p.category, o.quantity, o.unit_price, o.status FROM analytics.pg_orders o JOIN analytics.pg_products p ON o.product_id = p.product_id ORDER BY o.order_id;'
Require ((Scalar clickhouse 'SELECT count() FROM analytics.pg_orders;') -eq '8') 'Remote order count differs.'
Require ((Scalar clickhouse 'SELECT count() FROM analytics.pg_products;') -eq '5') 'Remote product count differs.'
End-Step 3

Begin-Step 4 'Local fact and mart definitions'
CH 'SHOW CREATE TABLE analytics.fact_orders;'
CH 'SHOW CREATE TABLE analytics.mart_daily_category;'
CH 'SELECT name, engine FROM system.tables WHERE database = ''analytics'' ORDER BY name;'
Require ((Scalar clickhouse "SELECT count() FROM system.tables WHERE database = 'analytics' AND name IN ('fact_orders','mart_daily_category') AND engine = 'ReplacingMergeTree';") -eq '2') 'Local engines differ.'
End-Step 4

Begin-Step 5 'Initial refresh and daily mart'
CH-File '02_refresh.sql'
CH $fact
CH "$daily ORDER BY order_date, category;"
CH $categories
Require ((Scalar clickhouse $factSig) -eq '8|7') 'Initial fact differs.'
End-Step 5

Begin-Step 6 'Independent reconciliation'
PG $pgTotals
CH $chTotals
Require ((Scalar postgres $pgSig) -eq (Scalar clickhouse $chSig)) 'Initial reconciliation failed.'
Require ((Scalar clickhouse $chSig) -eq '7|10|24400000') 'Unexpected initial mart totals.'
End-Step 6

Begin-Step 7 'New order: remote changes, mart stays stale'
Docker-Run compose exec -T -e PGCLIENTENCODING=UTF8 postgres psql -X -U postgres -d shop -v ON_ERROR_STOP=1 -a -f /lab/01_new_order.sql
CH 'SELECT count() AS remote_orders FROM analytics.pg_orders;'
CH $fact
PG $pgTotals
CH $chTotals
Require ((Scalar clickhouse 'SELECT count() FROM analytics.pg_orders;') -eq '9') 'Remote engine did not see order.'
Require ((Scalar clickhouse $factSig) -eq '8|7') 'Local fact unexpectedly changed.'
Require ((Scalar clickhouse $chSig) -eq '7|10|24400000') 'Local mart unexpectedly changed.'
End-Step 7

Begin-Step 8 'Refresh again and verify new day'
CH-File '02_refresh.sql'
CH "$daily WHERE order_date = '2026-01-16';"
CH $categories
Require ((Scalar clickhouse "SELECT count() FROM analytics.mart_daily_category FINAL WHERE order_date = '2026-01-16' AND category = 'Периферия' AND orders_cnt = 1 AND items_sold = 2 AND revenue = 11000;") -eq '1') 'New daily row differs.'
End-Step 8

Begin-Step 9 'Reconcile and repeat refresh without source changes'
PG $pgTotals
CH $chTotals
CH $fact
Require ((Scalar postgres $pgSig) -eq '8|12|25500000') 'Updated source totals differ.'
Require ((Scalar clickhouse $chSig) -eq (Scalar postgres $pgSig)) 'Updated reconciliation failed.'
Require ((Scalar clickhouse $factSig) -eq '9|8') 'Updated fact differs.'
CH-File '02_refresh.sql'
CH $chTotals
CH $fact
Require ((Scalar clickhouse $chSig) -eq '8|12|25500000') 'Repeat refresh changed totals.'
Require ((Scalar clickhouse $factSig) -eq '9|8') 'Repeat refresh changed fact.'
End-Step 9

Begin-Step 10 'Metadata and logical versus physical rows'
CH "SELECT database, name, engine FROM system.tables WHERE database = 'analytics' ORDER BY name;"
CH "SELECT table, sum(rows) AS rows_in_parts, count() AS parts FROM system.parts WHERE database = 'analytics' AND active GROUP BY table ORDER BY table;"
CH $fact
CH 'SELECT count() AS mart_logical_rows FROM analytics.mart_daily_category FINAL;'
Require ((Scalar clickhouse "SELECT count() FROM system.tables WHERE database = 'analytics' AND engine = 'PostgreSQL' AND name IN ('pg_products','pg_orders');") -eq '2') 'Remote engines differ.'
End-Step 10
Show-Line 'LAB 5 PASSED. All ten checks completed.'
Show-Line "Log file: $script:log"
