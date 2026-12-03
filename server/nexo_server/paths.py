"""Rutas de configuración según el sistema operativo."""
import os
import sys
from pathlib import Path

IS_WINDOWS = sys.platform == "win32"
OS_NAME = "windows" if IS_WINDOWS else "linux"


def config_dir() -> Path:
    if IS_WINDOWS:
        base = Path(os.environ.get("APPDATA", Path.home() / "AppData" / "Roaming"))
    else:
        base = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    path = base / "nexo"
    path.mkdir(parents=True, exist_ok=True)
    return path


def resource_path(name: str) -> Path:
    """Archivo incluido con el agente (funciona también dentro del .exe de PyInstaller)."""
    base = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))
    return base / name
