param([string]$KeilPath = 'C:\Keil_v5\UV4\UV4.exe')
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $KeilPath -PathType Leaf)) { throw 'Keil UV4 not found; specify -KeilPath.' }
$taskRoot = Split-Path -Parent $PSScriptRoot
$taskGatewayUser = Join-Path $taskRoot 'iot-firmware\01_Gateway\xAPP\User'
$taskLocalNetwork = Join-Path $taskGatewayUser 'local_network_config.h'
if (-not (Test-Path -LiteralPath $taskLocalNetwork)) {
    Copy-Item -LiteralPath (Join-Path $taskGatewayUser 'local_network_config.example.h') -Destination $taskLocalNetwork
    Write-Output 'Created ignored gateway network config from template; configure before hardware networking.'
}
$taskResults = Join-Path $taskRoot 'test-results'
New-Item -ItemType Directory -Path $taskResults -Force | Out-Null
$taskFailed = $false
foreach ($taskName in @('01_Gateway', '02_Sensor', '03_Actuator')) {
    $taskProject = Join-Path $taskRoot "iot-firmware\$taskName\xAPP\MDK-ARM\xAPP.uvprojx"
    if (-not (Test-Path -LiteralPath $taskProject)) { throw "Missing project: $taskName" }
    $taskLog = Join-Path $taskResults "keil-$taskName.log"
    $taskProcess = Start-Process -FilePath $KeilPath -ArgumentList @('-b', ('"' + $taskProject + '"'), '-o', ('"' + $taskLog + '"')) -WindowStyle Hidden -PassThru -Wait
    Write-Output "$taskName exit=$($taskProcess.ExitCode)"
    if (Test-Path -LiteralPath $taskLog) { Get-Content -LiteralPath $taskLog -Tail 6 }
    if ($taskProcess.ExitCode -gt 1 -or $taskProcess.ExitCode -lt 0) { $taskFailed = $true }
}
if ($taskFailed) { exit 1 }
