# Sends the lab-corp realm's inventory to Humifortis now, instead of waiting for the scheduled export.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$pass = ((Get-Content .env | Where-Object { $_ -like "LAB_KEYCLOAK_ADMIN_PASSWORD=*" }) -replace '^LAB_KEYCLOAK_ADMIN_PASSWORD=', '')
$token = (Invoke-RestMethod -Method Post -Uri http://localhost:8088/realms/master/protocol/openid-connect/token `
  -Body @{ grant_type = "password"; client_id = "admin-cli"; username = "admin"; password = $pass }).access_token
Invoke-RestMethod -Method Post -Headers @{ Authorization = "Bearer $token" } `
  -Uri "http://localhost:8088/realms/master/humifortis/inventory/export?realm=lab-corp"
