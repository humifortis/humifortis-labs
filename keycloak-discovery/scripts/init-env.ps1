# Creates .env from .env.example with random lab-only values. Leaves an existing .env alone.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
if (Test-Path .env) { Write-Output ".env exists: left as it is"; exit 0 }
function New-Random([int]$bytes, [int]$length) {
  $b = New-Object byte[] $bytes; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  ([Convert]::ToBase64String($b) -replace '[/+=]', '').Substring(0, $length)
}
$key = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($key)
$text = (Get-Content .env.example -Raw) `
  -replace '(?m)^LAB_DB_PASSWORD=.*$', "LAB_DB_PASSWORD=$(New-Random 24 24)" `
  -replace '(?m)^LAB_JWT_SECRET=.*$', "LAB_JWT_SECRET=$(New-Random 48 48)" `
  -replace '(?m)^LAB_SECRETS_KEY=.*$', "LAB_SECRETS_KEY=$([Convert]::ToBase64String($key))" `
  -replace '(?m)^LAB_KEYCLOAK_ADMIN_PASSWORD=.*$', "LAB_KEYCLOAK_ADMIN_PASSWORD=$(New-Random 24 16)"
[IO.File]::WriteAllText((Join-Path (Get-Location) ".env"), $text)
Write-Output ".env created. The Keycloak admin password is in .env (LAB_KEYCLOAK_ADMIN_PASSWORD)."
