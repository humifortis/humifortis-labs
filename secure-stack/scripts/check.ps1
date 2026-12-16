# Says whether every part of the stack answers. Reads only: it changes nothing and prints no secret.
. (Join-Path $PSScriptRoot 'lib.ps1')

$script:Failed = 0
function Ok([string]$m) { Write-Host "  ok    $m" }
function Bad([string]$m, [string]$why) { Write-Host "  FAIL  $m`n        $why"; $script:Failed++ }
function Skip([string]$m) { Write-Host "  --    $m" }
function Expect([string]$name, [string]$want, [string[]]$curlArgs) {
    $got = Get-HttpCode @curlArgs
    if ($got -eq $want) { Ok $name } else { Bad $name "expected HTTP $want, got $got. See TROUBLESHOOTING.md." }
}
function JobDone([string]$svc, [string]$name) {
    $state = (docker compose ps -a --format '{{.Service}} {{.State}} {{.ExitCode}}' $svc 2>$null | Out-String).Trim()
    if ($state -eq "$svc exited 0") { Ok $name }
    elseif (-not $state) { Bad $name 'the job has not run: docker compose up -d' }
    else { Bad $name "${state}: docker compose logs $svc" }
}

Write-Host 'Stack'
if ((Get-HttpCode "$LoginUrl/") -eq '000') { Bad "edge at $LoginUrl" 'no answer: docker compose ps edge, and the names in TROUBLESHOOTING.md' } else { Ok "edge answers at $LoginUrl" }
JobDone geoip 'geolocation databases downloaded'
JobDone connector 'connector downloaded and its checksum verified'
JobDone bootstrap 'Humifortis organisation, administrator and connector key created'

Write-Host 'Keycloak'
$issuer = ''
$discovery = & curl.exe -s --max-time 10 "$LoginUrl/realms/$Realm/.well-known/openid-configuration"
if ($discovery -match '"issuer":"([^"]*)"') { $issuer = $Matches[1] }
if ($issuer -eq "$LoginUrl/realms/$Realm") { Ok "realm $Realm, issuer $issuer" } else { Bad "realm $Realm" "issuer is '$issuer', expected $LoginUrl/realms/$Realm" }
$kcLogs = docker compose logs keycloak 2>$null | Out-String
if ($kcLogs -match [regex]::Escape("[Humifortis] humifortis_setup: realm $Realm")) { Ok 'connector set up the realm (login flow and event listener)' }
elseif ($kcLogs -match 'listed in HUMIFORTIS_REALMS but does not exist') { Bad 'connector setup' 'the realm does not exist: docker compose logs keycloak' }
else { Skip 'connector setup: no change logged (normal after the first start)' }

Write-Host 'Humifortis'
Expect 'Humifortis answers' '200' @("$ConsoleUrl/api/v1/health")
Expect "console at $ConsoleUrl" '200' @("$ConsoleUrl/")
if ((docker compose logs core 2>$null | Out-String) -match 'catalog_published.*[" ]rules"?[:=][1-9]') { Ok 'Humifortis is ready to judge logins' }
else { Bad 'Humifortis is not ready to judge logins' 'docker compose logs core' }

Write-Host 'Taskboard'
if ((docker compose ps --format '{{.Service}}' 2>$null) -contains 'taskboard') {
    Expect "Taskboard at $AppUrl" '302' @("$AppUrl/")
    Expect "Taskboard's API refuses a forged token" '401' @('-H', 'Authorization: Bearer not-a-token', "$AppUrl/api/tasks")
    if ((docker compose logs reminder-bot 2>$null | Out-String) -match 'reminder\(s\) sent') { Ok "reminder bot calls Taskboard's API" }
    else { Bad 'reminder bot' 'no call yet: docker compose logs reminder-bot' }
} else { Skip 'Taskboard not started (docker compose --profile taskboard up -d starts it)' }

Write-Host ''
if ($script:Failed -eq 0) { Write-Host 'Everything answers.' } else { Write-Host "$($script:Failed) check(s) failed."; exit 1 }
