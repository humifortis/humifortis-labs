# Downloads the connector release named in connector/checksums.txt and verifies its SHA-256.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..\connector")
$lines = Get-Content checksums.txt
$url = ($lines | Where-Object { $_ -like "# url: *" }) -replace '^# url: ', ''
$expected = (($lines | Where-Object { $_ -notlike "#*" -and $_ -match '\S' }) -split '\s+')[0]
Invoke-WebRequest -Uri $url -OutFile humifortis-keycloak-connector.jar -UseBasicParsing
$actual = (Get-FileHash humifortis-keycloak-connector.jar -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $expected.ToLower()) { throw "checksum mismatch: expected $expected, got $actual" }
Write-Output "humifortis-keycloak-connector.jar: OK"
