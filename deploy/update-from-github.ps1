# Aggiorna IronLog sul home server con l'ultima versione della repo su GitHub (branch main).
# Lo esegue in automatico l'attivita' pianificata "IronLog-Update" (vedi install-update-task.ps1).
#
# Cosa fa:
#   1. git fetch: se su GitHub non c'e' nulla di nuovo, esce subito
#   2. git merge --ff-only nella copia locale della repo (es. C:\ironlog)
#   3. copia i file dell'app in <Target>\apps\ironlog\
#      (il server li legge a ogni richiesta: niente riavvio)
#
# Se un file sul server e' stato modificato a mano (diverso dall'ultima versione della repo),
# NON lo sovrascrive: scrive un avviso in logs\update-ironlog.log e si ferma finche' non risolvi.
#
# Uso manuale (PowerShell come amministratore, dalla cartella della repo):
#   powershell -ExecutionPolicy Bypass -File deploy\update-from-github.ps1 -Target C:\home-server
#   aggiungi -Force per copiare tutto anche se non ci sono novita' (es. la prima volta)
param(
  [string]$Target = 'C:\home-server',
  [string]$Branch = 'main',
  [switch]$Force
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $Target 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'update-ironlog.log'

# File dell'app copiati sul server (percorsi relativi alla radice della repo)
$files = @('index.html', 'sw.js', 'manifest.webmanifest', 'chart.umd.min.js', 'icon-192.png', 'icon-512.png', 'recover.html')

function Log([string]$msg) {
  $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $msg"
  Add-Content -Path $log -Value $line -Encoding UTF8
  Write-Host $line
}
function Invoke-Git {
  $out = & git.exe -C $repo -c "safe.directory=$($repo -replace '\\', '/')" @args
  if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') non riuscito (codice $LASTEXITCODE)" }
  return $out
}

try {
  $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'serve PowerShell come amministratore (per copiare i file nella cartella del server)'
  }
  if (-not (Test-Path (Join-Path $repo '.git'))) { throw "$repo non e' una repo git clonata" }
  if (-not (Test-Path (Join-Path $Target 'server.js'))) { throw "In $Target non c'e' il server (server.js). Controlla il parametro -Target." }

  Invoke-Git fetch --quiet origin $Branch | Out-Null
  $old = "$(Invoke-Git rev-parse HEAD)".Trim()
  $new = "$(Invoke-Git rev-parse "origin/$Branch")".Trim()
  if ($old -eq $new -and -not $Force) { exit 0 }   # niente di nuovo

  $appDir = Join-Path $Target 'apps\ironlog'

  # Protezione: file modificati a mano sul server?
  if (-not $Force) {
    foreach ($f in $files) {
      $dest = Join-Path $appDir $f
      if (-not (Test-Path $dest)) { continue }
      # ls-tree non scrive errori se il file non c'e' (stderr + Stop interromperebbe lo script)
      if (-not "$(Invoke-Git ls-tree --name-only $old -- $f)".Trim()) { continue }   # file nuovo in questa versione
      $expected = "$(Invoke-Git rev-parse "${old}:$f")".Trim()
      $deployed = "$(Invoke-Git hash-object --path=$f $dest)".Trim()
      if ($deployed -ne $expected) {
        Log "ATTENZIONE: $dest e' stato modificato a mano e non corrisponde alla repo. Aggiornamento sospeso. Porta la modifica su GitHub (o scartala) e poi esegui questo script con -Force."
        exit 1
      }
    }
  }

  if ($old -ne $new) {
    Invoke-Git merge --ff-only --quiet "origin/$Branch" | Out-Null
    $changed = @(Invoke-Git diff --name-only $old $new)
  } else {
    $changed = @()
  }

  New-Item -ItemType Directory -Force -Path $appDir | Out-Null
  $copied = @()
  foreach ($f in $files) {
    $src = Join-Path $repo $f
    if (-not (Test-Path $src)) { continue }
    if ($Force -or $changed -contains $f -or -not (Test-Path (Join-Path $appDir $f))) {
      Copy-Item -Path $src -Destination (Join-Path $appDir $f) -Force
      $copied += $f
    }
  }
  if ($copied.Count) { Log "aggiornati: $($copied -join ', ')" }

  $short = $new.Substring(0, 7)
  $subject = "$(Invoke-Git log -1 --format=%s $new)"
  Log "OK: IronLog e' alla versione $short ($subject)"
} catch {
  Log "ERRORE: $($_.Exception.Message)"
  exit 1
}
