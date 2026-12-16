# The account protection showcase (SHOWCASE.md): real logins and API calls sent to Keycloak from outside the stack, as an
# attacker or a user would. Nothing is written into Humifortis: what you see there is what the product caught.
#
#   .\scripts\showcase.ps1           the list of stories
#   .\scripts\showcase.ps1 first     the five to run first, in order
#   .\scripts\showcase.ps1 a1        one story
param([string]$Story = '')
. (Join-Path $PSScriptRoot 'lib.ps1')

if ((Get-EnvValue DEMO_MODE) -ne 'true') {
    Write-Host 'DEMO_MODE is not true in .env: the showcase attacks the demonstration accounts, so it runs only on a demonstration stack.'
    exit 1
}
$Password = Get-EnvValue DEMO_USERS_PASSWORD
$BotSecret = Get-EnvValue BOT_CLIENT_SECRET
$Local = $LoginUrl -like '*.localhost*'
$Advanced = 'https://humifortis.com/docs/secure-stack/showcase#advanced-stories'

function Say([string[]]$lines) { $lines | ForEach-Object { Write-Host $_ } }
function Look([string[]]$where) { Write-Host "`n  Where to look in Humifortis (${ConsoleUrl}):"; $where | ForEach-Object { Write-Host "    - $_" }; Write-Host '' }
# an advanced story runs on a Secure Stack on a public machine; -Far: also from a second machine in another region
function Advanced([string]$id, [switch]$Far) {
    if (-not $Local) { return $true }
    Say "  $id is an advanced story: run it on a Secure Stack on a public machine (a VPS with a domain name, or a machine", `
        '  behind a tunnel), where every login comes from a real public address. On your computer every login comes from a', `
        '  private address, which has no place or network, and no header is ever faked to give it one.'
    if ($Far) { Say '  It also needs a second machine in another region: a cloud shell, or a small VPS.' }
    Say "  When and how to run it: $Advanced"
    $false
}
function PasswordLogin([string]$user, [string]$pass) {
    Get-HttpCode -X POST $TokenUrl -d grant_type=password -d client_id=showcase-cli -d scope=openid `
        --data-urlencode "username=$user" --data-urlencode "password=$pass"
}
function ClientLogin([string]$client, [string]$secret, [string]$scope = '') {
    $extra = @(); if ($scope) { $extra = @('--data-urlencode', "scope=$scope") }
    & curl.exe -s --max-time 10 -X POST $TokenUrl -d grant_type=client_credentials `
        --data-urlencode "client_id=$client" --data-urlencode "client_secret=$secret" @extra | Out-String
}
function Granted([string]$response, [string]$yes, [string]$no) { if ($response -match 'access_token') { $yes } else { $no } }

function Run-A1 {
    Say 'A1 Brute force: 8 wrong passwords on bob''s account, one every 2 seconds.'
    Say '  (Faster, Keycloak''s own quick-login check locks bob after two tries, and the guessing stops there.)'
    1..8 | ForEach-Object { Say "  attempt ${_}: Keycloak answers $(PasswordLogin bob "wrong-$_-$PID")"; if ($_ -lt 8) { Start-Sleep -Seconds 2 } }
    Say '  Keycloak alone refused 8 logins, and told no one.'
    Look 'Alerts: "Brute force" on bob', 'bob''s history: the 8 failures and the alert''s reasons', `
        'Then log in as bob with the right password (C3): refused while the account is under attack'
}
function Run-A2 {
    Say 'A2 Slow brute force: 20 wrong passwords on carol''s account, one every 15 seconds (about 5 minutes).', `
        '  Slower than 5 a minute, so the fast rule of A1 stays quiet and a lockout limit is never reached.'
    1..20 | ForEach-Object { Say "  attempt $_/20: $(PasswordLogin carol "slow-$_-$PID")"; if ($_ -lt 20) { Start-Sleep -Seconds 15 } }
    Say '  No alert: the guessing raises carol''s risk, and carol''s next logins are judged with it.'
    Look 'carol''s page: the risk raised to MEDIUM, and the 20 failures in the history'
}
function Run-A3 {
    Say 'A3 Password spraying: one common password tried on every account from one network.'
    if (-not (Advanced A3)) { return }
    'alice', 'bob', 'carol', 'dave', 'eve' | ForEach-Object { Say "  ${_}: $(PasswordLogin $_ 'Spring2026!')" }
    Look 'Alerts: "Multi account IP" for the network the attempts came from'
}
function Run-B5 {
    Say 'B5 Refresh token reused: eve''s refresh token is used, then used again, as a thief holding a copy would.'
    $resp = & curl.exe -s --max-time 10 -X POST $TokenUrl -d grant_type=password -d client_id=showcase-cli -d scope=openid `
        --data-urlencode username=eve --data-urlencode "password=$Password" | Out-String
    if ($resp -notmatch '"refresh_token":"([^"]*)"') { Say '  eve could not log in: is the stack started? .\scripts\check.ps1'; return }
    $first = $Matches[1]
    $refresh = { Get-HttpCode -X POST $TokenUrl -d grant_type=refresh_token -d client_id=showcase-cli --data-urlencode "refresh_token=$first" }
    Say "  the real user refreshes: Keycloak answers $(& $refresh)"
    Say "  the copy is used again:  Keycloak answers $(& $refresh) (refused: the realm rotates refresh tokens)"
    Look 'Alerts: "Risk escalated to HIGH" on eve, its reason the reused refresh token', 'eve''s history: the refused reuse'
}
function Run-D1 {
    Say 'D1 Machine accounts: the reminder bot logs in with its client ID and secret, then calls Taskboard''s API.', `
        '  It runs on its own every 5 minutes (docker compose logs reminder-bot).'
    Look 'Your accounts: reminder-bot and legacy-export, shown as machines, with their clients and roles', `
        'the finding on legacy-export: a machine account nobody owns (E2)'
}
function Run-D3 {
    Say 'D3 Scope escalation: the bot asks Keycloak for permissions (scopes) beyond the usual ones its client declares'
    Say '  (humifortis.baseline_scopes: profile email): address and phone.'
    Say "  Keycloak: $(Granted (ClientLogin reminder-bot $BotSecret 'address phone') 'granted, since the client allows them' 'refused')"
    Look 'Alerts: "Service account scope escalation" on reminder-bot, with the new scopes'
}
function Run-B1 {
    Say 'B1 Impossible travel: carol logs in at home, then from another continent a few minutes later.'
    if (-not (Advanced B1 -Far)) { return }
    Say '  Run this command twice: first from your computer, then, within 10 minutes, from a machine on another continent', `
        '  (a cloud shell, or a VPS in another region). Each run prints 200: carol is logged in.', `
        ('     curl -s -o /dev/null -w ''%{{http_code}}\n'' -X POST {0} \' -f $TokenUrl), `
        '       -d grant_type=password -d client_id=showcase-cli -d scope=openid -d username=carol \', `
        '       --data-urlencode password=<DEMO_USERS_PASSWORD from .env>'
    Look 'Alerts: "Impossible travel" on carol, with both places and the speed it would take', `
        'from a cloud machine, also "Interactive login from hosting address space": true, and kept visible'
}
function Run-D2 {
    Say 'D2 A leaked machine secret: the bot''s client ID and secret used from a network they were never used from.'
    if (-not (Advanced D2 -Far)) { return }
    Say '  Run this command twice: first from your computer (the secret''s usual network), then from a machine on another', `
        '  provider (a cloud shell, or a VPS in another region). Each run prints the start of a token: the secret works.', `
        ('     curl -s -X POST {0} \' -f $TokenUrl), `
        '       -d grant_type=client_credentials -d client_id=reminder-bot \', `
        '       --data-urlencode client_secret=<BOT_CLIENT_SECRET from .env> | cut -c1-40'
    Look 'Alerts: "Secret-based client from a network it never used" on reminder-bot, with both networks'
}
function Run-D4 {
    Say 'D4 A stale secret: legacy-export''s client declares that its secret is changed every day (humifortis.rotation_max_age_days: 1).', `
        '  Run it the day after the first start, when the secret is older than that.'
    Say "  Keycloak: $(Granted (ClientLogin legacy-export (Get-EnvValue EXPORT_CLIENT_SECRET)) 'granted: the secret still works' 'refused')"
    Look 'Alerts: "Client credential stale" on legacy-export, with how many times its rotation period the secret is old', `
        'on the first day: no alert, the secret is still younger than its rotation period'
}
function Run-ByHand([string]$id) {
    switch ($id) {
        'a4' { Say "A4 Automated client: drive a headless browser (Playwright, Puppeteer) through the login page at $AppUrl.", `
                   '  A plain HTTP script runs no JavaScript, sends no device signals and is not this alert (its guessing is A1 to A3).'
               Look 'Alerts: "Automated client"', 'the login''s decision: refused, and why' }
        'b2' { Say "B2 Tor: log in to $AppUrl as carol, with the right password, through Tor Browser."
               if (Advanced B2) { Look 'Alerts: "TOR exit node" on carol', 'the login''s decision: refused, and why' } }
        'b4' { Say "B4 Account takeover: in the browser bob already uses, open $LoginUrl/realms/secure-stack/account and log in as bob.", `
                   '  Within five minutes, under Personal info, change bob''s e-mail and save.'
               Look 'Alerts: "ATO consolidation" on bob: a login, then the e-mail changed, the classic way an account is stolen', `
                   'then F1: End sessions, or F4: Recover the account' }
        'b3' { Say "B3 Admin on a new device: in another browser (a new device), log in to $AppUrl as alice (an admin)."
               Look 'the login refused, and Alerts: "Privileged new device" on alice' }
        'c'  { Say 'C1 to C3 MFA only when it matters:', `
                   '  First login: the password, a code sent by e-mail (read it in Mailpit, http://localhost:8025), then an', `
                   '  authenticator app to set up (any app that shows 6-digit codes).', `
                   "  C1 log in to $AppUrl as bob again, in the same browser: the password only.", `
                   '  C2 the same in another browser (a new device): MFA is asked, a code by e-mail that confirms the device.', `
                   '  C3 run story a1, then log in as bob with the right password from a third browser: refused.'
               Look 'Journeys: each login''s decision, passed, MFA asked or refused, with its reasons' }
        'c4' { Say 'C4 Step-up failed: in Taskboard, as alice, click "Export all tasks" and enter a wrong code 3 times.'
               Look 'Alerts: "Challenge failed repeatedly" on alice' }
        'c5' { Say 'C5 Sensitive action: in Taskboard, as alice, click "Export all tasks": MFA is asked again before the export.'
               Look 'the step-up login''s decision and the factor Humifortis chose' }
        'e'  { Say 'E1 and E2 Your accounts: open Know your identities after the first start.'
               Look 'every account, and the admins (alice, dave) with the role that makes them admins', `
                   'legacy-export: a machine account with no owner', `
                   'dave, an admin who never logged in: not judged yet, with the days of observation left' }
        'f'  { Say 'F1 to F4 Act and recover: open an alert of a1, b3, b4 or b5 (or d3, for the bot) and use its actions.', `
                   '  Force a new password, Lock the account and Recover the account change the account itself: allow them first', `
                   '  in Humifortis, Settings, Enforcement, Account actions.'
               Look 'End sessions: the user is signed out everywhere in Keycloak', 'Force a new password, or Lock the account', `
                   'Disable the client, for a machine (reminder-bot allows it)', 'Recover the account, once its owner is confirmed' }
    }
}

function Show-List {
    Write-Host @'
The five to run first (.\scripts\showcase.ps1 first):
  1  b2   A login through Tor               advanced: on a public machine (on your computer, watch the video)
  2  a1   Brute force                       runs here
  3  c    MFA only when it matters          by hand, in a browser
  4  d1   Machine accounts, then d3         runs here
  5  f    End sessions                      by hand, from the alert

Every story:
  a1 a2 a3 a4     password attacks          (a3 advanced, run it last; a4 by hand)
  b2 b3 b4 b5     accounts taken over       (b2 advanced; b3 and b4 by hand)
  c c4 c5         MFA only when it matters  (by hand)
  d1 d3 d4        machine accounts          (d4 the day after the first start)
  e               your accounts
  f               act and recover

Advanced, on a Secure Stack on a public machine (SHOWCASE.md, Advanced stories):
  a3 b2           password spraying, a login through Tor
  b1 d2           impossible travel, a leaked machine secret: also from a second machine in another region

Run one: .\scripts\showcase.ps1 a1. What each one shows: SHOWCASE.md
'@
}

function Invoke-Story([string]$id) {
    if ($id -in 'a1', 'a2', 'a3', 'b1', 'b5', 'd1', 'd2', 'd3', 'd4') { & "Run-$($id.ToUpper())" }
    elseif ($id -in 'a4', 'b2', 'b3', 'b4', 'c', 'c4', 'c5', 'e', 'f') { Run-ByHand $id }
    else { Show-List; exit 1 }
}

switch ($Story.ToLower()) {
    '' { Show-List }
    'first' { foreach ($s in 'b2', 'a1', 'c', 'd1', 'd3', 'f') { Invoke-Story $s; Write-Host '' } }
    default { Invoke-Story $Story.ToLower() }
}
