"""Backend Windows: Core Audio (pycaw), teclas multimedia, SMTC y shutdown.

Los imports propios de Windows se hacen dentro de cada método, así el módulo
se puede importar (y testear) en Linux.
"""
import asyncio
import os
import subprocess

from .base import MEDIA_COMMANDS, POWER_ACTIONS, Platform, clamp_volume

DETACHED_PROCESS = 0x00000008
CREATE_NEW_PROCESS_GROUP = 0x00000200
CREATE_NO_WINDOW = 0x08000000


class WindowsPlatform(Platform):
    name = "windows"

    # ---- audio (Core Audio vía pycaw) ----
    @staticmethod
    def _endpoint():
        import comtypes
        from pycaw.pycaw import AudioUtilities

        comtypes.CoInitialize()  # cada hilo del pool necesita COM inicializado
        speakers = AudioUtilities.GetSpeakers()
        endpoint = getattr(speakers, "EndpointVolume", None)  # pycaw >= 2025
        if endpoint is not None:
            return endpoint
        from ctypes import POINTER, cast

        from comtypes import CLSCTX_ALL
        from pycaw.pycaw import IAudioEndpointVolume

        interface = speakers.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)
        return cast(interface, POINTER(IAudioEndpointVolume))

    def get_volume(self) -> int:
        return clamp_volume(round(self._endpoint().GetMasterVolumeLevelScalar() * 100))

    def set_volume(self, level: int) -> None:
        self._endpoint().SetMasterVolumeLevelScalar(clamp_volume(level) / 100, None)

    def get_muted(self) -> bool:
        return bool(self._endpoint().GetMute())

    def set_muted(self, muted: bool) -> None:
        self._endpoint().SetMute(1 if muted else 0, None)

    # ---- media ----
    def media(self, command: str) -> None:
        if command not in MEDIA_COMMANDS:
            raise ValueError(f"comando de media desconocido: {command}")
        self.press_media_key(command)

    def now_playing(self) -> dict | None:
        try:
            return asyncio.run(self._now_playing_async())
        except Exception:  # SMTC no disponible o sin reproductor
            return None

    @staticmethod
    async def _now_playing_async() -> dict | None:
        from winrt.windows.media.control import (
            GlobalSystemMediaTransportControlsSessionManager as Manager,
        )

        manager = await Manager.request_async()
        session = manager.get_current_session()
        if session is None:
            return None
        props = await session.try_get_media_properties_async()
        status = session.get_playback_info().playback_status  # 4 = playing, 5 = paused
        return {
            "status": {4: "playing", 5: "paused"}.get(int(status), "stopped"),
            "artist": props.artist or "",
            "title": props.title or "",
            "player": session.source_app_user_model_id or "",
        }

    # ---- energía ----
    def power(self, action: str) -> None:
        if action not in POWER_ACTIONS:
            raise ValueError(f"acción de energía desconocida: {action}")
        if action == "lock":
            import ctypes

            ctypes.windll.user32.LockWorkStation()
        elif action == "suspend":
            import ctypes

            # (hibernate=False, force=True, wakeupEventsDisabled=False)
            ctypes.windll.powrprof.SetSuspendState(False, True, False)
        else:
            flag = "/r" if action == "reboot" else "/s"
            subprocess.Popen(["shutdown", flag, "/t", "0"], creationflags=CREATE_NO_WINDOW)

    # ---- lanzador ----
    def open_target(self, target: str) -> None:
        os.startfile(target)  # type: ignore[attr-defined]  (solo existe en Windows)

    def run_command(self, command: str) -> None:
        subprocess.Popen(command, shell=True,
                         creationflags=DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
