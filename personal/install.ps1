# Installs a personal OpenMausBot build for this user, over whatever is in Programs, and starts it again.
#   personal/install.ps1 -Installer <setup.exe> -Version <x.y.z> -BackupRoot <folder>
# 1. closes the running app (its whole process tree, by pid: a polite close only hides its window);
# 2. runs the installer silently; 3. backs up the data folders while nothing has them open;
# 4. starts the installed app and waits for its server on 8799.
param(
  [Parameter(Mandatory = $true)][string]$Installer,
  [Parameter(Mandatory = $true)][string]$Version,
  [Parameter(Mandatory = $true)][string]$BackupRoot
)
$ErrorActionPreference = 'Continue'
$installed = Join-Path $env:LOCALAPPDATA 'Programs\openmausbot'
$exe = Join-Path $installed 'OpenMausBot.exe'
$backup = Join-Path $BackupRoot ((Get-Date -Format 'yyyyMMdd-HHmmss') + "-before-" + $Version)

function Count-App { @(Get-Process -Name 'OpenMausBot', 'cua-driver-background' -ErrorAction SilentlyContinue).Count }
function Wait-Port([int]$Seconds) {
  $deadline = (Get-Date).AddSeconds($Seconds)
  $listener = $null
  while ((Get-Date) -lt $deadline -and -not $listener) {
    Start-Sleep -Seconds 3
    $listener = Get-NetTCPConnection -LocalPort 8799 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
  }
  $listener
}

'--- 1. closing the running app'
$mains = Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'OpenMausBot.exe' -and $_.CommandLine -notmatch '--type=' }
foreach ($p in $mains) {
  '  main process {0}: {1}' -f $p.ProcessId, $p.ExecutablePath
  & taskkill.exe /PID $p.ProcessId /T /F 2>&1 | Out-Null
}
$deadline = (Get-Date).AddSeconds(30)
while ((Get-Date) -lt $deadline -and (Count-App) -gt 0) { Start-Sleep -Seconds 2 }
'  app processes left: ' + (Count-App)

'--- 2. the installer, silent'
$before = (Get-Item $exe -ErrorAction SilentlyContinue).VersionInfo.ProductVersion
Start-Process -FilePath $Installer -ArgumentList '/S' -Wait
$deadline = (Get-Date).AddMinutes(10)
do {
  Start-Sleep -Seconds 3
  # The installer may carry on as a copy of itself under another folder, but it keeps its own name.
  $running = @(Get-Process | Where-Object { $_.Name -like 'OpenMausBot-*setup*' }).Count
  $after = (Get-Item $exe -ErrorAction SilentlyContinue).VersionInfo.ProductVersion
} while ((Get-Date) -lt $deadline -and ($running -gt 0 -or -not $after))
'  installed exe version: ' + $before + ' -> ' + $after
'  app-update.yml in the installed copy: ' + (Test-Path (Join-Path $installed 'resources\app-update.yml'))
if (-not $after -or $running -gt 0) { 'STOP: the installer did not finish.'; exit 1 }

'--- 3. backing up the data folders to ' + $backup
New-Item -ItemType Directory -Path $backup -Force | Out-Null
foreach ($pair in @(@((Join-Path $env:USERPROFILE '.openmausbot'), 'dot-openmausbot'), @((Join-Path $env:APPDATA 'openmausbot'), 'roaming-openmausbot'))) {
  if (Test-Path $pair[0]) {
    & robocopy.exe $pair[0] (Join-Path $backup $pair[1]) /E /R:1 /W:1 /NFL /NDL /NP /NJH | Where-Object { $_.Trim() -match '^(Dirs|Files|Bytes) :' } | ForEach-Object { '  ' + $pair[1] + ': ' + (($_.Trim() -replace '\s+', ' ') -replace ' : ', ': ') }
  }
}

'--- 4. starting the installed app'
Start-Process -FilePath $exe
$listener = Wait-Port 180
if ($listener) {
  '  8799 is served by pid {0}: {1}' -f $listener.OwningProcess, (Get-CimInstance Win32_Process -Filter "ProcessId=$($listener.OwningProcess)").ExecutablePath
  Start-Sleep -Seconds 4
  try { $h = Invoke-RestMethod 'http://127.0.0.1:8799/api/health' -TimeoutSec 10; '  health: app={0} version={1} static={2}' -f $h.app, $h.version, $h.static } catch { '  health: no answer yet (' + $_.Exception.Message + ')' }
} else { '  nothing listens on 8799 yet' }
