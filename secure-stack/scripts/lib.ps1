# Shared by the PowerShell scripts: reads .env without running it, and builds the stack's public addresses.
Set-Location (Split-Path -Parent $PSScriptRoot)
if (-not (Test-Path .env)) { Write-Host "No .env: run .\scripts\init.ps1 first."; exit 1 }

$script:EnvFile = @{}
foreach ($line in Get-Content .env) {
    if ($line -match '^([A-Z_][A-Z0-9_]*)=(.*)$') { $script:EnvFile[$Matches[1]] = $Matches[2].Trim('"') }
}
function Get-EnvValue([string]$Name) { if ($script:EnvFile.ContainsKey($Name)) { $script:EnvFile[$Name] } else { '' } }

$Scheme = Get-EnvValue PUBLIC_SCHEME
$Suffix = Get-EnvValue PUBLIC_PORT_SUFFIX
$Realm = 'secure-stack'
$LoginUrl = "${Scheme}://$(Get-EnvValue LOGIN_HOST)$Suffix"
$AppUrl = "${Scheme}://$(Get-EnvValue APP_HOST)$Suffix"
$ConsoleUrl = "${Scheme}://$(Get-EnvValue CONSOLE_HOST)$Suffix"
$TokenUrl = "$LoginUrl/realms/$Realm/protocol/openid-connect/token"

# Windows' own curl.exe (not PowerShell's curl alias): the same requests as the shell scripts
# (a plain function: curl's own options such as -X and -d pass through $args untouched)
function Get-HttpCode {
    $code = & curl.exe -s -o NUL -w '%{http_code}' --max-time 10 @args
    if ($code) { $code } else { '000' }
}
