# Checks that each part of the lab answers: Humifortis, Mailpit, Keycloak, the lab realm and the connector.
$failed = 0
function Test-Url($name, $url) {
  try { Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 | Out-Null; Write-Output "OK    $name" }
  catch { Write-Output "FAIL  $name  ($url)"; $script:failed = 1 }
}
Test-Url "Humifortis API"       http://localhost:8080/api/v1/health
Test-Url "Mailpit"              http://localhost:8025/api/v1/info
Test-Url "Keycloak lab realm"   http://localhost:8088/realms/lab-corp
Test-Url "Humifortis connector" http://localhost:8088/realms/lab-corp/humifortis/health
exit $failed
