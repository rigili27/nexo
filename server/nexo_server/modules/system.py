"""Volumen, media, energía y estadísticas del sistema."""
import asyncio
import logging

import psutil

from ..platforms.base import clamp_volume
from .base import ActionError, Module, action

log = logging.getLogger("nexo.system")

TEMP_SENSORS = ("coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz")


class SystemModule(Module):
    name = "system"

    def __init__(self, platform):
        super().__init__(platform)
        psutil.cpu_percent(None)  # primera lectura "en blanco"

    # ---- audio ----
    @action
    def set_volume(self, level: int) -> dict:
        self.platform.set_volume(clamp_volume(level))
        return self._audio()

    @action
    def volume_step(self, delta: int) -> dict:
        self.platform.set_volume(clamp_volume(self.platform.get_volume() + int(delta)))
        return self._audio()

    @action
    def set_mute(self, muted: bool) -> dict:
        self.platform.set_muted(bool(muted))
        return self._audio()

    @action
    def toggle_mute(self) -> dict:
        self.platform.set_muted(not self.platform.get_muted())
        return self._audio()

    def _audio(self) -> dict:
        try:
            return {"volume": self.platform.get_volume(), "muted": self.platform.get_muted()}
        except Exception as exc:  # sin dispositivo de audio, etc.
            log.debug("audio no disponible: %s", exc)
            return {"volume": None, "muted": None}

    # ---- media ----
    @action
    def media(self, command: str) -> dict:
        try:
            self.platform.media(command)
        except ValueError as exc:
            raise ActionError(str(exc)) from exc
        return {}

    # ---- energía ----
    @action
    def power(self, action: str) -> dict:  # noqa: A002 (nombre del protocolo)
        try:
            self.platform.power(action)
        except ValueError as exc:
            raise ActionError(str(exc)) from exc
        return {}

    # ---- estado ----
    @staticmethod
    def _stats() -> dict:
        mem = psutil.virtual_memory()
        stats = {"cpu": psutil.cpu_percent(None), "ram": mem.percent,
                 "ram_used_gb": round(mem.used / 1e9, 1), "ram_total_gb": round(mem.total / 1e9, 1),
                 "temp": None, "battery": None, "charging": None}
        temps = getattr(psutil, "sensors_temperatures", lambda: {})()
        for sensor in TEMP_SENSORS:
            if temps.get(sensor):
                stats["temp"] = round(max(t.current for t in temps[sensor]), 1)
                break
        battery = psutil.sensors_battery()
        if battery is not None:
            stats["battery"] = round(battery.percent)
            stats["charging"] = battery.power_plugged
        return stats

    @action
    def get_state(self) -> dict:
        return {**self._audio(), "now_playing": self.platform.now_playing(), "stats": self._stats()}

    async def state(self) -> dict:
        return await asyncio.to_thread(self.get_state)
