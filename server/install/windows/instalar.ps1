# Instala el agente Nexo en Windows y lo arranca solo al iniciar sesión.
# Uso (PowerShell COMO ADMINISTRADOR, desde la carpeta server\):
#   Set-ExecutionPolicy -Scope Process Bypass
#   .\install\windows\instalar.ps1
# Requisito: Python 3.10+ instalado desde python.org (con "Add to PATH").

$ErrorActionPreference = "Stop"
$ServerDir = (Resolve-Path "$PSScriptRoot\..\..").Path
$Port = 8765

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw "Abrí PowerShell como Administrador (hace falta para el firewall)." }

Write-Host "-> Creando entorno de Python en $ServerDir\.venv"
py -3 -m venv "$ServerDir\.venv"
& "$ServerDir\.venv\Scripts\python.exe" -m pip install -q --upgrade pip
& "$ServerDir\.venv\Scripts\python.exe" -m pip install -q -r "$ServerDir\requirements.txt"

Write-Host "-> Abriendo el firewall para la red privada (TCP $Port y mDNS)"
Get-NetFirewallRule -DisplayName "Nexo*" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName "Nexo (app)" -Direction Inbound -Protocol TCP -LocalPort $Port `
    -Action Allow -Profile Private | Out-Null
New-NetFirewallRule -DisplayName "Nexo (mDNS)" -Direction Inbound -Protocol UDP -LocalPort 5353 `
    -Action Allow -Profile Private | Out-Null

Write-Host "-> Creando la tarea programada 'Nexo' (al iniciar sesión, sin ventana)"
$action = New-ScheduledTaskAction -Execute "$ServerDir\.venv\Scripts\pythonw.exe" `
    -Argument "-m nexo_server" -WorkingDirectory $ServerDir
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit 0 -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName "Nexo" -Action $action -Trigger $trigger -Settings $settings `
    -Principal $principal -Force | Out-Null
Start-ScheduledTask -TaskName "Nexo"

$netProfile = (Get-NetConnectionProfile | Select-Object -First 1).NetworkCategory
if ($netProfile -ne "Private") {
    Write-Warning "Tu red WiFi está como '$netProfile'. Cambiala a 'Privada' (Configuración > Red > propiedades) para que el teléfono pueda conectarse."
}

Write-Host ""
Write-Host "OK. Nexo ya está corriendo. Cuando el teléfono pida emparejarse, el PIN aparece en una ventana."
Write-Host "Log: $env:APPDATA\nexo\nexo.log   |   Botones: $env:APPDATA\nexo\config.yaml"
