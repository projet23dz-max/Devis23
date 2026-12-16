<# Devis23 — arrêt des services avant désinstallation ou mise à jour. Les DONNÉES (C:\Devis23) sont CONSERVÉES. #>
param([Parameter(Mandatory = $true)][string]$Root)
$ErrorActionPreference = "Continue"
$pgBin = Join-Path $Root "pgsql\bin"
Stop-ScheduledTask -TaskName "Devis23 API" -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "Devis23 API" -Confirm:$false -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like "*$Root*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
if (Get-Service "Devis23-PostgreSQL" -ErrorAction SilentlyContinue) {
  Stop-Service "Devis23-PostgreSQL" -Force -ErrorAction SilentlyContinue
  if (Test-Path "$pgBin\pg_ctl.exe") { & "$pgBin\pg_ctl.exe" unregister -N "Devis23-PostgreSQL" } else { & sc.exe delete "Devis23-PostgreSQL" | Out-Null }
}
Get-NetFirewallRule -DisplayName "Devis23 API*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
exit 0
