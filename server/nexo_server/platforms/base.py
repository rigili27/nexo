"""Interfaz común: cada sistema operativo implementa estas operaciones."""
import subprocess
from abc import ABC, abstractmethod

MEDIA_COMMANDS = ("play_pause", "next", "previous")
POWER_ACTIONS = ("lock", "suspend", "reboot", "shutdown")


class Platform(ABC):
    name = "base"

    # ---- audio ----
    @abstractmethod
    def get_volume(self) -> int: ...

    @abstractmethod
    def set_volume(self, level: int) -> None: ...

    @abstractmethod
    def get_muted(self) -> bool: ...

    @abstractmethod
    def set_muted(self, muted: bool) -> None: ...

    # ---- media ----
    @abstractmethod
    def media(self, command: str) -> None: ...

    def now_playing(self) -> dict | None:
        return None

    # ---- energía ----
    @abstractmethod
    def power(self, action: str) -> None: ...

    # ---- lanzador ----
    @abstractmethod
    def open_target(self, target: str) -> None:
        """Abre una URL, archivo o carpeta con la app predeterminada."""

    @abstractmethod
    def run_command(self, command: str) -> None:
        """Ejecuta un comando definido en config.yaml, desacoplado del agente."""

    # ---- utilidades ----
    @staticmethod
    def _run(args: list[str], timeout: float = 5) -> str:
        result = subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=True)
        return result.stdout.strip()

    @staticmethod
    def press_media_key(command: str) -> None:
        from pynput.keyboard import Controller, Key

        key = {
            "play_pause": Key.media_play_pause,
            "next": Key.media_next,
            "previous": Key.media_previous,
        }[command]
        kb = Controller()
        kb.press(key)
        kb.release(key)


def clamp_volume(level: int) -> int:
    return max(0, min(100, int(level)))
