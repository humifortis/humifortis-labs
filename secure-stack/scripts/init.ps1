# Creates .env from .env.example, with a random value for every secret. Leaves an existing .env alone.
# Prints where each password is kept, never a password.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
if (Test-Path .env) { Write-Host '.env exists: left as it is.'; exit 0 }

$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
function New-Bytes([int]$n) { $b = New-Object byte[] $n; $rng.GetBytes($b); $b }
function New-Random([int]$n) {
    $chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
    -join (New-Bytes ($n * 2) | Where-Object { $_ -lt 248 } | Select-Object -First $n | ForEach-Object { $chars[$_ % 62] })
}
function New-Value([string]$name) {
    switch ($name) {
        'SECRETS_KEY' { [Convert]::ToBase64String((New-Bytes 32)) }
        'HUMIFORTIS_API_KEY' { 'hf_ss_' + (New-Random 40) }
        { $_ -in 'JWT_SECRET', 'AUDIT_HMAC_KEY', 'OTP_HMAC_SECRET' } { New-Random 48 }
        default { New-Random 24 }
    }
}

$out = foreach ($line in Get-Content .env.example) {
    if ($line -match '^([A-Z][A-Z0-9_]*)=$') { "$($Matches[1])=$(New-Value $Matches[1])" } else { $line }
}
# LF line endings and no byte-order mark, as Docker Compose reads it
[System.IO.File]::WriteAllText((Join-Path (Get-Location) '.env'), (($out -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
# readable by you only
& icacls .env /inheritance:r /grant:r "${env:USERNAME}:(R,W)" | Out-Null

Write-Host @'
.env created, readable by you only. Every password and secret is in it:
  Humifortis console      HUMIFORTIS_ADMIN_EMAIL and HUMIFORTIS_ADMIN_PASSWORD
  Keycloak admin console  user "admin", KEYCLOAK_ADMIN_PASSWORD
  Demonstration users     alice, bob, carol, dave, eve: DEMO_USERS_PASSWORD
Next: docker compose --profile taskboard up -d
'@
