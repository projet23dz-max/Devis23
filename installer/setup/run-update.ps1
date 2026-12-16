<# Devis23 — mise à jour du serveur depuis l'application.
   1) Appelé par le serveur (compte SYSTEM) après téléchargement vérifié par SHA-256 et sauvegarde :
      crée une tâche planifiée distincte (elle continue après l'arrêt du serveur) qui relance ce script avec -Run.
   2) -Run : lance l'installateur en silencieux et note le résultat dans C:\Devis23\logs\update-*.log
      et C:\Devis23\logs\update-result.json (lu par le serveur au démarrage). #>
param([Parameter(Mandatory = $true)][string]$Installer, [switch]$Run, [string]$DataRoot = "C:\Devis23")
$ErrorActionPreference = "Stop"
$logs = Join-Path $DataRoot "logs"
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$result = Join-Path $logs "update-result.json"
function Done([bool]$ok, [string]$msg) {
  @{ ok = $ok; message = $msg; installer = (Split-Path $Installer -Leaf); at = (Get-Date).ToString("o") } | ConvertTo-Json | Set-Content -Path $result -Encoding UTF8
}

if (-not $Run) {
  Start-Transcript -Path (Join-Path $logs ("update-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-a.log")) -Force | Out-Null
  try {
    if (-not (Test-Path $Installer)) { throw "Installateur introuvable : $Installer" }
    Remove-Item $result -Force -ErrorAction SilentlyContinue
    $t = "Devis23 - Mise a jour"
    Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue
    $ps = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Installer `"$Installer`" -DataRoot `"$DataRoot`" -Run"
    $a = New-ScheduledTaskAction -Execute $ps -Argument $arg -WorkingDirectory (Split-Path $Installer)
    $p = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $s = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $t -Action $a -Principal $p -Settings $s | Out-Null
    Start-ScheduledTask -TaskName $t
    Write-Host "Tâche de mise à jour lancée : $Installer"
    Stop-Transcript | Out-Null; exit 0
  } catch {
    Write-Host "ERREUR : $_"; Done $false "$_"; Stop-Transcript | Out-Null; exit 1
  }
}

# -Run : dans la tâche planifiée, hors du processus du serveur.
# Depuis 2.0.19 : chaque étape est un processus séparé avec une durée maximale (plus jamais de blocage sans fin),
# et les scripts PowerShell de l'installation sont lancés d'ici (console de la tâche) et non par l'installateur.
Start-Transcript -Path (Join-Path $logs ("update-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-b.log")) -Force | Out-Null
$Root = Split-Path -Parent $PSScriptRoot
$ps = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
function Step([string]$what, [string]$exe, [string[]]$argv, [int]$minutes) {
  Write-Host ("{0} {1} (max {2} min)" -f (Get-Date -Format "HH:mm:ss"), $what, $minutes)
  $p = Start-Process -FilePath $exe -ArgumentList $argv -PassThru -WindowStyle Hidden
  $null = $p.Handle   # sinon ExitCode reste vide (PowerShell 5.1)
  if (-not $p.WaitForExit($minutes * 60000)) {
    Write-Host "  bloqué : arrêt forcé (PID $($p.Id))"
    & taskkill.exe /PID $p.Id /T /F | Out-Null
    throw "$what : aucune fin après $minutes min (étape bloquée)"
  }
  Write-Host ("{0}   code {1}" -f (Get-Date -Format "HH:mm:ss"), $p.ExitCode)
  return $p.ExitCode
}
function Revive {
  # remettre le serveur en marche quoi qu'il arrive (même version si la nouvelle n'a pas pu être configurée)
  try { Start-Service "Devis23-PostgreSQL" -ErrorAction SilentlyContinue } catch { }
  try { Start-ScheduledTask -TaskName "Devis23 API" -ErrorAction Stop; Write-Host "Serveur relancé" } catch { Write-Host "Relance du serveur impossible : $_" }
}
try {
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$DataRoot\updates\server\*" } |
    ForEach-Object { Write-Host "Ancienne installation encore active arrêtée : $($_.Path)"; Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
  Write-Host "Mise à jour : $Installer (dossier $Root)"
  $null = Step "1/3 Arrêt de la version en service" $ps @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$Root\setup\uninstall-server.ps1`"", "-Root", "`"$Root`"") 5
  $c = Step "2/3 Copie des fichiers" $Installer @("/S", "/NOPS") 15
  if ($c -ne 0) { throw "L'installateur a échoué (code $c)" }
  $c = Step "3/3 Configuration et démarrage" $ps @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$Root\setup\setup-server.ps1`"", "-Root", "`"$Root`"", "-DataRoot", "`"$DataRoot`"") 20
  if ($c -ne 0) { throw "La configuration a échoué (code $c). Voir C:\Devis23\logs\install-*.log" }
  Done $true "OK"
} catch {
  Write-Host "ERREUR : $_"; Revive; Done $false "$_"
}
Stop-Transcript | Out-Null
exit 0
