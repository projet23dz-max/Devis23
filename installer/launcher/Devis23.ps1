<#
  Devis23 — lanceur des postes (et du poste serveur).
  • Lit l'adresse du serveur (%ProgramData%\Devis23\client.ini, sinon %LOCALAPPDATA%\Devis23\client.ini)
  • Vérifie que le serveur répond ; sinon propose de corriger l'adresse
  • Met à jour ce poste si le serveur fournit une version plus récente (empreinte SHA-512 vérifiée)
  • Ouvre l'interface dans une fenêtre d'application Microsoft Edge (l'interface est servie par le serveur : toujours à jour)
#>
Add-Type -AssemblyName System.Windows.Forms, Microsoft.VisualBasic
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ini = @("$env:LOCALAPPDATA\Devis23\client.ini", "$env:ProgramData\Devis23\client.ini") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $ini) { $ini = "$env:LOCALAPPDATA\Devis23\client.ini" }
function Read-Ini { $h = @{}; if (Test-Path $ini) { Get-Content $ini | ForEach-Object { if ($_ -match '^(\w+)=(.*)$') { $h[$matches[1]] = $matches[2].Trim() } } }; $h }
function Save-Server([string]$s) {
  $h = Read-Ini; $h.server = $s
  $dir = Split-Path $ini; New-Item -ItemType Directory -Force $dir | Out-Null
  try { ($h.Keys | ForEach-Object { "$_=$($h[$_])" }) | Set-Content $ini -Encoding ASCII }
  catch { $script:ini = "$env:LOCALAPPDATA\Devis23\client.ini"; New-Item -ItemType Directory -Force (Split-Path $ini) | Out-Null; ($h.Keys | ForEach-Object { "$_=$($h[$_])" }) | Set-Content $ini -Encoding ASCII }
}
function Normalize([string]$u) {
  $u = $u.Trim(); if (-not $u) { return "" }
  if ($u -notmatch '^https?://') { $u = "http://$u" }
  $x = [Uri]$u; $port = if ($x.IsDefaultPort -and $x.Scheme -eq 'http' -and $u -notmatch ':\d+') { 4710 } else { $x.Port }
  return "$($x.Scheme)://$($x.Host):$port"
}
function Health([string]$s, [int]$timeout = 6) { try { $r = Invoke-RestMethod "$s/api/health" -TimeoutSec $timeout; return ($r.app -eq 'Devis23') } catch { return $false } }

# Le serveur peut mettre une à deux minutes à démarrer (démarrage de Windows, mise à jour en cours) :
# on attend en silence avec une petite fenêtre « جارٍ الاتصال… » avant de demander une autre adresse.
function Wait-Server([string]$s, [int]$seconds = 150) {
  if (Health $s) { return $true }
  $f = New-Object System.Windows.Forms.Form
  $f.Text = "Devis23"; $f.Size = New-Object Drawing.Size(440, 170); $f.StartPosition = "CenterScreen"
  $f.FormBorderStyle = "FixedDialog"; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.TopMost = $true; $f.RightToLeft = "Yes"
  $l = New-Object System.Windows.Forms.Label; $l.Dock = "Top"; $l.Height = 80; $l.TextAlign = "MiddleCenter"
  $l.Font = New-Object Drawing.Font("Segoe UI", 10)
  $b = New-Object System.Windows.Forms.Button; $b.Text = "إلغاء / Annuler"; $b.Width = 140; $b.Left = 145; $b.Top = 88
  $script:cancel = $false; $b.Add_Click({ $script:cancel = $true })
  $f.Controls.Add($b); $f.Controls.Add($l); $f.Show(); $f.Refresh()
  $t0 = Get-Date; $ok = $false
  try {
    while (-not $script:cancel -and ((Get-Date) - $t0).TotalSeconds -lt $seconds) {
      $left = [int]($seconds - ((Get-Date) - $t0).TotalSeconds)
      $l.Text = "جارٍ الاتصال بالسيرفر… ($left ث)`nConnexion au serveur en cours…`n$s"
      [System.Windows.Forms.Application]::DoEvents()
      if (Health $s 3) { $ok = $true; break }
      for ($i = 0; $i -lt 20 -and -not $script:cancel; $i++) { Start-Sleep -Milliseconds 100; [System.Windows.Forms.Application]::DoEvents() }
    }
  } finally { $f.Close(); $f.Dispose() }
  return $ok
}

$cfg = Read-Ini
$server = Normalize ($cfg.server)
if ($server) { [void](Wait-Server $server) }
while (-not $server -or -not (Health $server)) {
  $msg = if ($server) { "تعذّر الاتصال بالسيرفر $server`nImpossible de joindre le serveur.`n`nأدخل عنوان السيرفر (مثال 192.168.1.10:4710) أو اترك كما هو لإعادة المحاولة:" } else { "أدخل عنوان سيرفر Devis23 (مثال 192.168.1.10:4710)`nAdresse du serveur Devis23 :" }
  $in = [Microsoft.VisualBasic.Interaction]::InputBox($msg, "Devis23", $server)
  if ($in -eq "") { exit 0 }   # Annuler
  $server = Normalize $in
  if ($server) { Save-Server $server }
}

# Mise à jour de ce poste (installateur fourni par le serveur)
try {
  $myVer = (Get-Content (Join-Path $here "version.txt") -ErrorAction SilentlyContinue | Select-Object -First 1)
  $isServer = Test-Path (Join-Path $here "..\setup\setup-server.ps1")
  if (-not $isServer -and $myVer) {
    $u = Invoke-RestMethod "$server/api/updates/client" -TimeoutSec 8
    $cmp = { param($a, $b) $pa = $a.Split('.') | ForEach-Object { [int]$_ }; $pb = $b.Split('.') | ForEach-Object { [int]$_ }; for ($i = 0; $i -lt 3; $i++) { if ($pa[$i] -ne $pb[$i]) { return $pa[$i] - $pb[$i] } }; 0 }
    if ($u.version -and (& $cmp $u.version $myVer) -gt 0) {
      $ok = [System.Windows.Forms.MessageBox]::Show("تحديث Devis23 ($($u.version)) متوفر. تثبيت الآن؟`nMise à jour disponible : $($u.version). Installer maintenant ?", "Devis23", "YesNo", "Information")
      if ($ok -eq "Yes") {
        $f = Join-Path $env:TEMP $u.file
        Invoke-WebRequest "$server$($u.url)" -OutFile $f -UseBasicParsing
        $sha = [Security.Cryptography.SHA512]::Create()
        $fs = [IO.File]::OpenRead($f); try { $b64 = [Convert]::ToBase64String($sha.ComputeHash($fs)) } finally { $fs.Close() }
        if ($b64 -ne $u.sha512) { Remove-Item $f -Force; throw "Empreinte invalide : mise à jour refusée" }
        Start-Process $f -ArgumentList "/S" -Wait
        Start-Process "wscript.exe" -ArgumentList "`"$here\Devis23.vbs`""
        exit 0
      }
    }
  }
} catch { [System.Windows.Forms.MessageBox]::Show("تعذّر التحديث / Mise à jour impossible : $($_.Exception.Message)", "Devis23") | Out-Null }

# Ouverture : fenêtre d'application Edge (profil dédié), sinon navigateur par défaut
$edge = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\msedge.exe" -ErrorAction SilentlyContinue).'(default)'
if (-not $edge) { $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1 }
$edgeProfile = Join-Path $env:LOCALAPPDATA "Devis23\edge-profile"
if ($edge) { Start-Process $edge -ArgumentList "--app=$server/", "--user-data-dir=`"$edgeProfile`"", "--no-first-run", "--disable-features=Translate", "--window-size=1366,860" }
else { Start-Process "$server/" }
