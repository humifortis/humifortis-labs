# Downloads the connector release named in connector/checksums.txt and verifies its SHA-256. A jar whose SHA-256 differs is
# deleted: Keycloak never loads it.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..\connector")
$jar = "humifortis-keycloak-connector.jar"
$lines = Get-Content checksums.txt
$url = ($lines | Where-Object { $_ -like "# url: *" }) -replace '^# url: ', ''
$expected = (($lines | Where-Object { $_ -notlike "#*" -and $_ -match '\S' }) -split '\s+')[0].ToLower()
Invoke-WebRequest -Uri $url -OutFile $jar -UseBasicParsing
$actual = (Get-FileHash $jar -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $expected) {
  Remove-Item $jar -Force
  throw "FAIL  ${jar}: SHA-256 $actual, expected $expected. The jar was deleted."
}
Write-Output "OK    ${jar}: SHA-256 $actual"
