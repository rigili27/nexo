# OPCIONAL: genera dist\Nexo.exe (un solo archivo, sin necesitar Python instalado)
# para llevar el agente a otra PC con Windows. Ejecutar desde la carpeta server\
# después de instalar.ps1 (usa el mismo .venv).
$ErrorActionPreference = "Stop"
$py = ".\.venv\Scripts\python.exe"
& $py -m pip install -q pyinstaller
& $py -m PyInstaller --noconfirm --onefile --noconsole --name Nexo `
    --add-data "nexo_server\default_config.yaml;." `
    --hidden-import pynput.keyboard._win32 --hidden-import pynput.mouse._win32 `
    --collect-submodules uvicorn --collect-submodules winrt --collect-submodules pycaw `
    install\windows\nexo_entry.py
Write-Host "Listo: dist\Nexo.exe. Para que arranque solo, poné un acceso directo en shell:startup"
Write-Host "y creá las reglas de firewall como en instalar.ps1."
