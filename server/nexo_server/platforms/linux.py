"""Backend Linux: PipeWire (wpctl), MPRIS (playerctl), systemd."""
import re
import shutil
import subprocess

from .base import MEDIA_COMMANDS, POWER_ACTIONS, Platform, clamp_volume

SINK = "@DEFAULT_AUDIO_SINK@"


class LinuxPlatform(Platform):
    name = "linux"

    def _volume_info(self) -> tuple[int, bool]:
        out = self._run(["wpctl", "get-volume", SINK])  # "Volume: 0.45 [MUTED]"
        match = re.search(r"([\d.]+)", out)
        level = round(float(match.group(1)) * 100) if match else 0
        return clamp_volume(level), "MUTED" in out

    def get_volume(self) -> int:
        return self._volume_info()[0]

    def get_muted(self) -> bool:
        return self._volume_info()[1]

    def set_volume(self, level: int) -> None:
        self._run(["wpctl", "set-volume", "-l", "1.0", SINK, f"{clamp_volume(level) / 100:.2f}"])

    def set_muted(self, muted: bool) -> None:
        self._run(["wpctl", "set-mute", SINK, "1" if muted else "0"])

    def media(self, command: str) -> None:
        if command not in MEDIA_COMMANDS:
            raise ValueError(f"comando de media desconocido: {command}")
        if shutil.which("playerctl"):
            arg = {"play_pause": "play-pause", "next": "next", "previous": "previous"}[command]
            try:
                self._run(["playerctl", arg])
                return
            except subprocess.CalledProcessError:
                pass  # no hay reproductor MPRIS: probamos con la tecla multimedia
        self.press_media_key(command)

    def now_playing(self) -> dict | None:
        if not shutil.which("playerctl"):
            return None
        try:
            out = self._run(
                ["playerctl", "metadata", "--format", "{{status}}\t{{artist}}\t{{title}}\t{{playerName}}"]
            )
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            return None
        parts = out.split("\t")
        if len(parts) != 4:
            return None
        status, artist, title, player = parts
        return {"status": status.lower(), "artist": artist, "title": title, "player": player}

    def power(self, action: str) -> None:
        if action not in POWER_ACTIONS:
            raise ValueError(f"acción de energía desconocida: {action}")
        if action == "lock":
            for cmd in (["cinnamon-screensaver-command", "-l"], ["loginctl", "lock-session"],
                        ["xdg-screensaver", "lock"]):
                if shutil.which(cmd[0]):
                    subprocess.Popen(cmd, start_new_session=True)
                    return
            raise RuntimeError("no encontré cómo bloquear la sesión")
        arg = {"suspend": "suspend", "reboot": "reboot", "shutdown": "poweroff"}[action]
        subprocess.Popen(["systemctl", arg], start_new_session=True)

    def open_target(self, target: str) -> None:
        subprocess.Popen(["xdg-open", target], start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def run_command(self, command: str) -> None:
        subprocess.Popen(command, shell=True, start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
