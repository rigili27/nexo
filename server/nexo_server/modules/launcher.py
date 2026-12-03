"""Botones configurables: abrir apps, URLs o ejecutar comandos de config.yaml.

Por seguridad, la app solo puede ejecutar botones definidos en el archivo de
configuración de la PC; nunca comandos arbitrarios enviados desde el teléfono.
"""
import logging
import shutil

import yaml

from ..paths import OS_NAME, config_dir, resource_path
from .base import ActionError, Module, action

log = logging.getLogger("nexo.launcher")


def config_path():
    path = config_dir() / "config.yaml"
    if not path.exists():
        shutil.copy(resource_path("default_config.yaml"), path)
        log.info("Creé la configuración inicial en %s", path)
    return path


def _for_this_os(value):
    """Un valor puede ser texto (todos los SO) o un dict {linux: ..., windows: ...}."""
    if isinstance(value, dict):
        return value.get(OS_NAME)
    return value


class LauncherModule(Module):
    name = "launcher"

    def _buttons(self) -> list[dict]:
        # se relee en cada pedido: editás config.yaml y la app lo ve al refrescar
        try:
            data = yaml.safe_load(config_path().read_text("utf-8")) or {}
        except yaml.YAMLError as exc:
            raise ActionError(f"config.yaml tiene un error de formato: {exc}") from exc
        buttons = []
        for i, raw in enumerate(data.get("buttons") or []):
            if not isinstance(raw, dict) or not raw.get("name"):
                continue
            open_target = _for_this_os(raw.get("open"))
            command = _for_this_os(raw.get("command"))
            if not open_target and not command:
                continue  # este botón no aplica a este sistema operativo
            buttons.append({
                "id": str(raw.get("id") or i),
                "name": str(raw["name"]),
                "icon": str(raw.get("icon", "apps")),
                "color": str(raw.get("color", "")),
                "open": open_target,
                "command": command,
            })
        return buttons

    @action
    def list(self) -> dict:
        return {"buttons": [{k: b[k] for k in ("id", "name", "icon", "color")} for b in self._buttons()],
                "config_path": str(config_path())}

    @action
    def run(self, id: str) -> dict:  # noqa: A002
        button = next((b for b in self._buttons() if b["id"] == str(id)), None)
        if button is None:
            raise ActionError("ese botón ya no existe en config.yaml")
        if button["open"]:
            self.platform.open_target(button["open"])
        else:
            self.platform.run_command(button["command"])
        return {"name": button["name"]}
