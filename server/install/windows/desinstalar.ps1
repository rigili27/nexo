# Quita la tarea programada y las reglas de firewall de Nexo (PowerShell como Administrador).
Stop-ScheduledTask -TaskName "Nexo" -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "Nexo" -Confirm:$false -ErrorAction SilentlyContinue
Get-NetFirewallRule -DisplayName "Nexo*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
Get-Process pythonw -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -like "*nexo*" } | Stop-Process -Force
Write-Host "Nexo desinstalado. Tu configuración sigue en $env:APPDATA\nexo (borrala si querés)."
