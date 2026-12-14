# Downloads the connector release named in connector/checksums.txt and verifies its SHA-256. A jar whose SHA-256 differs is
# deleted: Keycloak never loads it.
$ErrorActionPreference = "Stop"
$dir = Join-Path $PSScriptRoot "..\connector"
$name = "humifortis-keycloak-connector.jar"
$jar = Join-Path $dir $name
$lines = Get-Content (Join-Path $dir "checksums.txt")
$url = ($lines | Where-Object { $_ -like "# url: *" }) -replace '^# url: ', ''
$expected = (($lines | Where-Object { $_ -notlike "#*" -and $_ -match '\S' }) -split '\s+')[0].ToLower()
Invoke-WebRequest -Uri $url -OutFile $jar -UseBasicParsing
$actual = (Get-FileHash $jar -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $expected) {
  Remove-Item $jar -Force
  throw "FAIL  ${name}: SHA-256 $actual, expected $expected. The jar was deleted."
}
Write-Output "OK    ${name}: SHA-256 $actual"
