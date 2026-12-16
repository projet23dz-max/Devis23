<#
  Devis23 — installation / mise à jour du serveur (lancée par Devis23-Server-Setup.exe, en administrateur).
  1. PostgreSQL 18 (binaires fournis) : initialisation, service Windows « Devis23-PostgreSQL », écoute locale uniquement
  2. Base « devis23 » : schéma, règles, permissions (scripts rejouables), rôles à mots de passe aléatoires
  3. Configuration C:\Devis23\config\devis.env (lisible seulement par les administrateurs et SYSTEM)
  4. Serveur Devis23 : tâche « Devis23 API » au démarrage de Windows (port 4710), sauvegardes intégrées
  5. Pare-feu (réseau local + Tailscale), vérification
  Réinstallation / mise à jour : les données (C:\Devis23) sont conservées.
#>
param(
  [Parameter(Mandatory = $true)][string]$Root,
  [string]$DataRoot = "C:\Devis23",
  [int]$ApiPort = 4710
)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path $Root).Path
$logs = Join-Path $DataRoot "logs"
New-Item -ItemType Directory -Force -Path $DataRoot, $logs, "$DataRoot\config", "$DataRoot\backups", "$DataRoot\updates\client", "$DataRoot\tmp" | Out-Null
Start-Transcript -Path (Join-Path $logs ("install-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")) -Force | Out-Null
$tmp = Join-Path $DataRoot "tmp"
$meSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
& icacls $tmp /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" "*${meSid}:(OI)(CI)F" /Q | Out-Null
$env:TEMP = $tmp; $env:TMP = $tmp

$pgBin   = Join-Path $Root "pgsql\bin"
$node    = Join-Path $Root "node\node.exe"
$srv     = Join-Path $Root "server"
$pgData  = Join-Path $DataRoot "pgdata"
$envFile = Join-Path $DataRoot "config\devis.env"
$svcName = "Devis23-PostgreSQL"
$task    = "Devis23 API"

function Step($m) { Write-Host ""; Write-Host ("==> {0}  [{1}]" -f $m, (Get-Date -Format "HH:mm:ss")) }
function Run([string]$exe, [string[]]$argv, [string]$what) { & $exe @argv; if ($LASTEXITCODE -ne 0) { throw "$what a échoué (code $LASTEXITCODE)" } }
function New-Secret([int]$len = 32) {
  $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
  $bytes = New-Object byte[] $len
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
}
function Test-PortFree([int]$p) { try { $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $p); $l.Start(); $l.Stop(); return $true } catch { return $false } }
function Read-Env { $h = @{}; if (Test-Path $envFile) { Get-Content $envFile | ForEach-Object { if ($_ -match '^([A-Z_]+)=(.*)$') { $h[$matches[1]] = $matches[2] } } }; return $h }
function Write-Env([hashtable]$h) {
  $lines = @("# Devis23 — configuration du serveur (générée par l'installateur). Ne pas partager.")
  foreach ($k in ($h.Keys | Sort-Object)) { $lines += "$k=$($h[$k])" }
  [IO.File]::WriteAllLines($envFile, $lines, (New-Object Text.UTF8Encoding $false))
}

try {
  if ([Environment]::OSVersion.Version.Major -lt 10) { throw "Windows 10 / 11 requis pour le serveur Devis23" }
  foreach ($f in @("$pgBin\initdb.exe", "$pgBin\pg_ctl.exe", "$pgBin\postgres.exe", $node, "$srv\dist\server.js", "$srv\dist\setup-db.js")) {
    if (-not (Test-Path $f)) { throw "Fichier manquant dans l'installation : $f" }
  }
  # dossier de configuration : administrateurs + SYSTEM uniquement
  & icacls "$DataRoot\config" /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" /Q | Out-Null
  $cfg = Read-Env

  # ------------------------------------------------------------------ arrêt de l'ancienne version (mise à jour)
  Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
  Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*$srv*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

  # ------------------------------------------------------------------ 0. Visual C++ 2015-2022 (x64), requis par PostgreSQL
  Step "Visual C++ (x64)"
  $vc = Join-Path $Root "setup\vc_redist.x64.exe"
  # l'installateur (NSIS 32 bits) lance PowerShell 32 bits : System32 y est redirigé vers SysWOW64 → Sysnative = vrai System32
  $sys = Join-Path $env:SystemRoot $(if ([Environment]::Is64BitProcess) { "System32" } else { "Sysnative" })
  # déjà installé (clé 64 bits « Installed » + DLL présentes) : on ne relance pas l'installateur (plusieurs minutes sur un PC lent)
  $vcOk = $false
  try {
    $k = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64).OpenSubKey("SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64")
    $vcOk = $k -and ($k.GetValue("Installed") -eq 1) -and ([int]$k.GetValue("Minor") -ge 40) -and
      (@("vcruntime140.dll", "vcruntime140_1.dll", "msvcp140.dll") | Where-Object { -not (Test-Path (Join-Path $sys $_)) }).Count -eq 0
    if ($vcOk) { Write-Host "Visual C++ déjà présent : $($k.GetValue('Version'))" }
  } catch { $vcOk = $false }
  if ((Test-Path $vc) -and -not $vcOk) {
    $p = Start-Process $vc -ArgumentList "/install", "/quiet", "/norestart" -Wait -PassThru
    # 0 = installé, 1638 = version égale ou plus récente déjà présente, 3010/1641 = redémarrage conseillé
    if (@(0, 1638, 3010, 1641) -notcontains $p.ExitCode) { throw "Installation de Visual C++ (x64) échouée (code $($p.ExitCode))" }
    Write-Host "Visual C++ : code $($p.ExitCode)"
  }
  foreach ($d in @("vcruntime140.dll", "vcruntime140_1.dll", "msvcp140.dll")) {
    if (-not (Test-Path (Join-Path $sys $d))) { throw "Composant Windows manquant : $d (Visual C++ 2015-2022 x64). Installez https://aka.ms/vs/17/release/vc_redist.x64.exe puis relancez l'installation." }
  }

  # ------------------------------------------------------------------ 1. PostgreSQL
  Step "PostgreSQL 18"
  $fresh = -not (Test-Path (Join-Path $pgData "PG_VERSION"))
  if (-not $fresh -and (-not $cfg.PG_PORT -or -not $cfg.PG_SUPERUSER_PASSWORD)) {
    $aside = "$pgData-incomplet-" + (Get-Date -Format "yyyyMMdd-HHmmss")
    if (Get-Service $svcName -ErrorAction SilentlyContinue) { Stop-Service $svcName -Force -ErrorAction SilentlyContinue; & "$pgBin\pg_ctl.exe" unregister -N $svcName | Out-Null }
    Start-Sleep -Seconds 2
    Rename-Item $pgData $aside
    Write-Host "Configuration absente : ancien dossier de données déplacé vers $aside (rien n'est supprimé)."
    $fresh = $true
  }
  if ($fresh) {
    $pgPort = 5482
    while (-not (Test-PortFree $pgPort)) { $pgPort++; if ($pgPort -gt 5510) { throw "Aucun port libre pour PostgreSQL (5482-5510)" } }
    $superPass = New-Secret 32
    $pwFile = Join-Path $tmp ("cp-" + [guid]::NewGuid().ToString() + ".txt")
    [IO.File]::WriteAllText($pwFile, $superPass)
    try { Run "$pgBin\initdb.exe" @("-D", $pgData, "-U", "postgres", "-E", "UTF8", "--no-locale", "--auth=scram-sha-256", "--pwfile=$pwFile") "Initialisation PostgreSQL" }
    finally { Remove-Item $pwFile -Force -ErrorAction SilentlyContinue }
    Add-Content -Path (Join-Path $pgData "postgresql.conf") -Value @(
      "", "# --- Devis23 ---", "listen_addresses = 'localhost'", "port = $pgPort", "timezone = 'Africa/Algiers'",
      "log_timezone = 'Africa/Algiers'", "max_connections = 50", "shared_buffers = 256MB")
    $cfg.PG_PORT = "$pgPort"; $cfg.PG_SUPERUSER_PASSWORD = $superPass
    Write-Env $cfg   # écrit tout de suite : une installation interrompue peut reprendre
  } else {
    $pgPort = [int]$cfg.PG_PORT; $superPass = $cfg.PG_SUPERUSER_PASSWORD
    Write-Host "Données existantes conservées ($pgData)."
  }
  & icacls $pgData /grant "*S-1-5-20:(OI)(CI)M" /T /Q | Out-Null
  if (Get-Service $svcName -ErrorAction SilentlyContinue) { Stop-Service $svcName -Force -ErrorAction SilentlyContinue; & "$pgBin\pg_ctl.exe" unregister -N $svcName | Out-Null }
  Run "$pgBin\pg_ctl.exe" @("register", "-N", $svcName, "-U", "NT AUTHORITY\NetworkService", "-D", $pgData, "-S", "auto", "-w") "Enregistrement du service PostgreSQL"
  Start-Service $svcName

  # ------------------------------------------------------------------ 2. Base de données
  Step "Base de données"
  if (-not $cfg.APP_DB_PASSWORD) { $cfg.APP_DB_PASSWORD = New-Secret 32 }
  if (-not $cfg.BACKUP_DB_PASSWORD) { $cfg.BACKUP_DB_PASSWORD = New-Secret 32 }
  if (-not $cfg.JWT_SECRET) { $cfg.JWT_SECRET = New-Secret 64 }
  $env:PG_PORT = "$pgPort"; $env:PG_SUPERUSER_PASSWORD = $superPass; $env:APP_DB_PASSWORD = $cfg.APP_DB_PASSWORD
  $env:BACKUP_DB_PASSWORD = $cfg.BACKUP_DB_PASSWORD; $env:SQL_DIR = (Join-Path $Root "database")
  Run $node @("$srv\dist\setup-db.js") "Préparation de la base"
  Remove-Item Env:\PG_SUPERUSER_PASSWORD, Env:\APP_DB_PASSWORD, Env:\BACKUP_DB_PASSWORD -ErrorAction SilentlyContinue

  # ------------------------------------------------------------------ 3. Configuration
  $cfg.DATABASE_URL = "postgresql://devis_app:$($cfg.APP_DB_PASSWORD)@127.0.0.1:$pgPort/devis23"
  $cfg.BACKUP_DATABASE_URL = "postgresql://devis_backup:$($cfg.BACKUP_DB_PASSWORD)@127.0.0.1:$pgPort/devis23"
  $cfg.SUPER_DATABASE_URL = "postgresql://postgres:$superPass@127.0.0.1:$pgPort/devis23"
  $cfg.HOST = "0.0.0.0"; $cfg.PORT = "$ApiPort"; $cfg.DATA_DIR = $DataRoot; $cfg.PG_BIN = $pgBin
  Write-Env $cfg

  # installateur des postes : servi par /api/updates/client (mise à jour des postes sans Internet)
  $updSrc = Join-Path $Root "updates\client"
  if (Test-Path (Join-Path $updSrc "latest.yml")) {
    Get-ChildItem "$DataRoot\updates\client" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Copy-Item (Join-Path $updSrc "*") "$DataRoot\updates\client" -Force
  }

  # ------------------------------------------------------------------ 4. Service Devis23
  Step "Service Devis23 API (port $ApiPort)"
  Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
  $launcher = Join-Path $Root "setup\run-api.cmd"
  @("@echo off", "cd /d `"$srv`"", "set DATA_DIR=$DataRoot", "`"$node`" `"$srv\dist\server.js`" >> `"$logs\api.log`" 2>&1") | Set-Content -Path $launcher -Encoding ASCII
  $action    = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/c `"`"$launcher`"`"" -WorkingDirectory $srv
  $trigger   = New-ScheduledTaskTrigger -AtStartup
  $settings  = New-ScheduledTaskSettingsSet -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
  $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
  Register-ScheduledTask -TaskName $task -Action $action -Trigger $trigger -Settings $settings -Principal $principal | Out-Null
  Start-ScheduledTask -TaskName $task

  # ------------------------------------------------------------------ 5. Pare-feu + vérification
  Step "Pare-feu"
  Get-NetFirewallRule -DisplayName "Devis23 API*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
  New-NetFirewallRule -DisplayName "Devis23 API (LAN)" -Direction Inbound -Protocol TCP -LocalPort $ApiPort -Profile Private, Domain -Action Allow | Out-Null
  New-NetFirewallRule -DisplayName "Devis23 API (Tailscale)" -Direction Inbound -Protocol TCP -LocalPort $ApiPort -RemoteAddress "100.64.0.0/10" -Action Allow | Out-Null

  Step "Microsoft Edge (PDF)"
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  if ($edge) { Write-Host "Edge : $edge" } else { Write-Host "ATTENTION : Microsoft Edge introuvable : les PDF ne pourront pas être créés tant qu'Edge n'est pas installé." }

  Step "Vérification"
  $h = $null
  for ($i = 0; $i -lt 60; $i++) { try { $h = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/health" -TimeoutSec 5; if ($h.ok) { break } } catch { }; Start-Sleep -Seconds 1 }
  if (-not $h -or -not $h.ok) {
    if (Test-Path "$logs\api.log") { Get-Content "$logs\api.log" -Tail 40 }
    throw "Le serveur ne répond pas sur http://127.0.0.1:$ApiPort (voir $logs)"
  }
  $ips = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" }).IPAddress
  $lines = @("Devis23 version $($h.version) installé et démarré.", "", "Adresse à saisir sur les postes des employés :") + ($ips | ForEach-Object { "  http://${_}:$ApiPort" }) +
           @("", "Première connexion : admin / Admin@2026 (changement obligatoire)", "Données et sauvegardes : $DataRoot")
  [IO.File]::WriteAllLines((Join-Path $DataRoot "LISEZ-MOI.txt"), $lines, (New-Object Text.UTF8Encoding $true))
  $lines | ForEach-Object { Write-Host $_ }
  Stop-Transcript | Out-Null
  exit 0
} catch {
  Write-Host "ERREUR : $_"
  Write-Host "  (ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim()))"
  Stop-Transcript | Out-Null
  exit 1
}
