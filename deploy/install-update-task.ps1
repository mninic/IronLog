# Crea l'attivita' pianificata "IronLog-Update" che ogni pochi minuti controlla GitHub
# e aggiorna IronLog sul home server (vedi update-from-github.ps1).
# Esegui in PowerShell COME AMMINISTRATORE, dalla cartella della repo clonata (es. C:\ironlog):
#   powershell -ExecutionPolicy Bypass -File deploy\install-update-task.ps1 -Target C:\home-server
param(
  [string]$Target = 'C:\home-server',
  [int]$Minutes = 5
)
$ErrorActionPreference = 'Stop'
$name = 'IronLog-Update'
$script = Join-Path $PSScriptRoot 'update-from-github.ps1'
$repo = Split-Path -Parent $PSScriptRoot

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw 'Serve PowerShell come amministratore: menu Start, cerca PowerShell, clic destro, "Esegui come amministratore".'
}
if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
  throw 'Git non trovato. Installalo con "winget install Git.Git", poi chiudi e riapri PowerShell.'
}
if (-not (Test-Path (Join-Path $repo '.git'))) { throw "$repo non e' una repo git clonata" }
if (-not (Test-Path (Join-Path $Target 'server.js'))) { throw "In $Target non c'e' il server (server.js). Controlla il parametro -Target." }

# L'attivita' gira con il TUO utente, cosi' usa le credenziali GitHub salvate quando hai fatto il clone.
# La password (quella di Windows, non il PIN) serve per farla girare anche quando non sei collegato.
$cred = Get-Credential -UserName "$env:USERDOMAIN\$env:USERNAME" `
  -Message 'Password di Windows di questo utente (non il PIN): serve per aggiornare IronLog anche quando non hai fatto login'

$action   = New-ScheduledTaskAction -Execute 'powershell.exe' `
              -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -Target `"$Target`"" `
              -WorkingDirectory $repo
$trigger  = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $Minutes)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
              -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew

Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest `
  -User $cred.UserName -Password $cred.GetNetworkCredential().Password -Force | Out-Null

Write-Host "OK: ogni $Minutes minuti IronLog controlla GitHub e si aggiorna da solo." -ForegroundColor Green
Write-Host "Log degli aggiornamenti: $Target\logs\update-ironlog.log"
