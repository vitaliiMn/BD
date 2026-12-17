$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
Set-Location $PSScriptRoot
docker compose up -d --wait
if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL start failed' }
$files = '01_schema.sql', '02_roles.sql', '03_test_data.sql', '04_access_checks.sql'
New-Item -ItemType Directory -Force -Path logs | Out-Null
docker compose exec -T postgres psql -U postgres -d course_db -c 'SELECT version();' | Tee-Object -FilePath logs/version.txt
if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL connection failed' }
foreach ($file in $files) {
    Write-Host "Running $file"
    $ErrorActionPreference = 'Continue'
    docker compose exec -T -e PGCLIENTENCODING=UTF8 postgres psql -X -U postgres -d course_db -v ON_ERROR_STOP=1 -a -f "/sql/$file" 2>&1 | Tee-Object -FilePath "logs/$file.txt"
    $status = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($status -ne 0) { throw "Failed: $file" }
}
Write-Host 'All four scripts completed successfully. See logs.'
