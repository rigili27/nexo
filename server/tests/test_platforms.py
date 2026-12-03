import subprocess
import sys
import types
from unittest import mock

import pytest

from nexo_server.platforms import linux as linux_mod
from nexo_server.platforms import windows as win_mod


# ---------------------------------------------------------------- Linux
@pytest.fixture
def linux():
    return linux_mod.LinuxPlatform()


def test_linux_volume_parsing(linux):
    with mock.patch.object(linux, "_run", return_value="Volume: 0.45 [MUTED]"):
        assert linux.get_volume() == 45
        assert linux.get_muted() is True
    with mock.patch.object(linux, "_run", return_value="Volume: 1.00"):
        assert linux.get_volume() == 100
        assert linux.get_muted() is False


def test_linux_set_volume_clamps(linux):
    with mock.patch.object(linux, "_run") as run:
        linux.set_volume(150)
    run.assert_called_once_with(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "1.00"])


def test_linux_media_uses_playerctl_or_falls_back(linux):
    with mock.patch("shutil.which", return_value="/usr/bin/playerctl"), \
         mock.patch.object(linux, "_run") as run:
        linux.media("play_pause")
    run.assert_called_once_with(["playerctl", "play-pause"])

    with mock.patch("shutil.which", return_value=None), \
         mock.patch.object(linux, "press_media_key") as key:
        linux.media("next")
    key.assert_called_once_with("next")


def test_linux_power(linux):
    with mock.patch("subprocess.Popen") as popen:
        linux.power("shutdown")
    assert popen.call_args.args[0] == ["systemctl", "poweroff"]
    with pytest.raises(ValueError):
        linux.power("rm -rf")


# ---------------------------------------------------------------- Windows
class FakeEndpoint:
    def __init__(self):
        self.level, self.mute = 0.3, 0

    def GetMasterVolumeLevelScalar(self):
        return self.level

    def SetMasterVolumeLevelScalar(self, v, _ctx):
        self.level = v

    def GetMute(self):
        return self.mute

    def SetMute(self, m, _ctx):
        self.mute = m


@pytest.fixture
def windows():
    return win_mod.WindowsPlatform()


def test_windows_volume(windows):
    ep = FakeEndpoint()
    with mock.patch.object(win_mod.WindowsPlatform, "_endpoint", return_value=ep):
        assert windows.get_volume() == 30
        windows.set_volume(75)
        assert ep.level == 0.75
        windows.set_muted(True)
        assert windows.get_muted() is True


def test_windows_shutdown_and_reboot(windows):
    with mock.patch("subprocess.Popen") as popen:
        windows.power("shutdown")
        windows.power("reboot")
    assert popen.call_args_list[0].args[0] == ["shutdown", "/s", "/t", "0"]
    assert popen.call_args_list[1].args[0] == ["shutdown", "/r", "/t", "0"]


def test_windows_lock_and_suspend(windows, monkeypatch):
    windll = mock.MagicMock()
    monkeypatch.setattr("ctypes.windll", windll, raising=False)
    windows.power("lock")
    windows.power("suspend")
    windll.user32.LockWorkStation.assert_called_once()
    windll.powrprof.SetSuspendState.assert_called_once_with(False, True, False)


def test_windows_media_keys(windows):
    with mock.patch.object(windows, "press_media_key") as key:
        windows.media("previous")
    key.assert_called_once_with("previous")


def test_windows_open_and_command(windows, monkeypatch):
    startfile = mock.MagicMock()
    monkeypatch.setattr(win_mod.os, "startfile", startfile, raising=False)
    windows.open_target("https://example.com")
    startfile.assert_called_once_with("https://example.com")
    with mock.patch("subprocess.Popen") as popen:
        windows.run_command("calc")
    assert popen.call_args.args[0] == "calc"
    assert popen.call_args.kwargs["shell"] is True


def test_windows_now_playing_without_smtc_returns_none(windows, monkeypatch):
    monkeypatch.setitem(sys.modules, "winrt", None)  # paquete ausente
    assert windows.now_playing() is None
