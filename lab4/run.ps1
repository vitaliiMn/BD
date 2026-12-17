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
    $shown = foreach ($arg in $cmd) {
        if ("$arg" -match '[\s;{}]') { "'" + ("$arg" -replace "'", "''") + "'" } else { "$arg" }
    }
    Show-Line ("PS> docker " + ($shown -join ' '))
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & docker @cmd 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    foreach ($line in $output) { Show-Line ($line.ToString()) }
    if ($code -ne 0) { throw "Docker command failed (exit $code)" }
}
function Query([string]$service, [string]$sql) {
    Docker-Run compose exec -T -e PGCLIENTENCODING=UTF8 $service psql -X -U postgres -d appdb -v ON_ERROR_STOP=1 -c $sql
}
function Sql-File([string]$service, [string]$file) {
    Docker-Run compose exec -T -e PGCLIENTENCODING=UTF8 $service psql -X -U postgres -d appdb -v ON_ERROR_STOP=1 -a -f "/sql/$file"
}
function Scalar([string]$service, [string]$sql) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $result = & docker compose exec -T -e PGCLIENTENCODING=UTF8 $service psql -X -qAt -U postgres -d appdb -v ON_ERROR_STOP=1 -c $sql 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    if ($code -ne 0) { throw ($result -join " ") }
    return (($result -join "").Trim())
}
function Begin-Step([int]$n, [string]$title) {
    if (-not $NoPause) { Clear-Host }
    Show-Line ("===== STEP {0:D2}: {1} =====" -f $n,$title)
}
function End-Step([int]$n) {
    Show-Line ("STEP {0:D2}: OK" -f $n)
    if (-not $NoPause) {
        Read-Host ("Save screenshot {0:D2}.png in screenshots, then press Enter" -f $n) | Out-Null
    }
}
function Require([bool]$ok,[string]$message) {
    if (-not $ok) { throw $message }
}
$hash = "SELECT md5(COALESCE(string_agg(row_to_json(p)::text, ',' ORDER BY product_id), '')) FROM app.products p;"
function Wait-Match {
    $target = Scalar publisher $hash
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        try {
            if ((Scalar subscriber $hash) -eq $target) {
                Show-Line ("Rows match. Observed wait: {0:N2} s" -f $timer.Elapsed.TotalSeconds)
                return
            }
        } catch { }
        Start-Sleep -Seconds 1
    } while ($timer.Elapsed.TotalSeconds -lt 120)
    throw 'Replication did not converge within 120 seconds. Check container logs.'
}
$rows = 'SELECT product_id, sku, price, stock FROM app.products ORDER BY product_id;'

Begin-Step 1 'Start two PostgreSQL services'
Docker-Run compose up -d --wait --wait-timeout 120
Docker-Run version --format '{{.Client.Version}} / {{.Server.Version}}'
Docker-Run compose version
Docker-Run info --format 'Docker engine: {{.OSType}}/{{.Architecture}}; memory bytes: {{.MemTotal}}'
Query publisher 'SELECT version();'
Docker-Run compose ps
Require ((Scalar publisher 'SELECT count(*) FROM app.products;') -eq '3') 'Publisher is not fresh. Do not rerun without checking data.'
Require ((Scalar subscriber 'SELECT count(*) FROM app.products;') -eq '0') 'Subscriber is not fresh. Do not rerun without checking data.'
Require ((Scalar subscriber "SELECT count(*) FROM pg_subscription WHERE subname='products_sub';") -eq '0') 'Subscription already exists.'
End-Step 1

Begin-Step 2 'WAL level and publication'
Query publisher 'SHOW wal_level;'
Query publisher 'SELECT pubname, puballtables, pubinsert, pubupdate, pubdelete, pubtruncate FROM pg_publication;'
Require ((Scalar publisher 'SHOW wal_level;') -eq 'logical') 'wal_level is not logical.'
Require ((Scalar publisher "SELECT pubinsert AND pubupdate AND pubdelete FROM pg_publication WHERE pubname='products_pub';") -eq 't') 'Publication not configured.'
End-Step 2

Begin-Step 3 'Initial data before subscription'
Query publisher 'TABLE app.products;'
Query subscriber 'SELECT count(*) AS rows_before_subscription FROM app.products;'
End-Step 3

Begin-Step 4 'Create subscription'
Sql-File subscriber '01_create_subscription.sql'
Require ((Scalar subscriber "SELECT subenabled FROM pg_subscription WHERE subname='products_sub';") -eq 't') 'Subscription not enabled.'
End-Step 4

Begin-Step 5 'Initial replication'
Wait-Match
Query subscriber 'SELECT * FROM app.products ORDER BY product_id;'
Require ((Scalar subscriber 'SELECT count(*) FROM app.products;') -eq '3') 'Initial copy is incomplete.'
End-Step 5

Begin-Step 6 'INSERT, UPDATE and DELETE on publisher'
Sql-File publisher '02_changes.sql'
End-Step 6

Begin-Step 7 'Compare both databases'
Wait-Match
Query publisher $rows
Query subscriber $rows
$sig = "SELECT string_agg(product_id::text || ':' || price::text || ':' || stock::text, ',' ORDER BY product_id) FROM app.products;"
Require ((Scalar subscriber $sig) -eq '1:4500.00:10,2:2400.00:12,4:12800.00:7') 'Unexpected result after changes.'
End-Step 7

Begin-Step 8 'Replication monitoring'
Sql-File publisher '03_monitor_publisher.sql'
Sql-File subscriber '04_monitor_subscriber.sql'
Require ((Scalar publisher "SELECT active FROM pg_replication_slots WHERE slot_name='products_sub';") -eq 't') 'Replication slot not active.'
End-Step 8

Begin-Step 9 'Pause subscriber, insert, recover'
Docker-Run compose stop subscriber
Docker-Run compose ps -a
Sql-File publisher '05_pause_insert.sql'
Query publisher "SELECT slot_name, active, confirmed_flush_lsn FROM pg_replication_slots WHERE slot_name='products_sub';"
Require ((Scalar publisher "SELECT active FROM pg_replication_slots WHERE slot_name='products_sub';") -eq 'f') 'Slot is unexpectedly active.'
Docker-Run compose start subscriber
Wait-Match
Query subscriber 'SELECT product_id, sku, price, stock FROM app.products WHERE product_id = 5;'
Require ((Scalar subscriber 'SELECT count(*) FROM app.products WHERE product_id=5 AND price=6900.00 AND stock=9;') -eq '1') 'Row from pause was not applied.'
End-Step 9

Begin-Step 10 'DDL does not replicate automatically'
Sql-File publisher '06_ddl_publisher.sql'
Query subscriber "SELECT to_regclass('app.audit_notes') AS subscriber_table;"
Require ((Scalar subscriber "SELECT to_regclass('app.audit_notes') IS NULL;") -eq 't') 'DDL unexpectedly appeared.'
End-Step 10

Show-Line '===== OPTIONAL: ADD TABLE AND REFRESH PUBLICATION ====='
Sql-File subscriber '07_ddl_subscriber.sql'
Sql-File publisher '08_add_publication.sql'
Sql-File subscriber '09_refresh_subscription.sql'
$timer = [Diagnostics.Stopwatch]::StartNew()
do {
    $copied = Scalar subscriber 'SELECT count(*) FROM app.audit_notes WHERE note_id=1;'
    if ($copied -eq '1') { break }
    Start-Sleep -Seconds 1
} while ($timer.Elapsed.TotalSeconds -lt 120)
Require ($copied -eq '1') 'Audit table initial copy did not finish.'
Query subscriber 'TABLE app.audit_notes;'
Show-Line 'LAB 4 PASSED. All ten checks and additional table refresh completed.'
Show-Line "Log file: $script:log"
