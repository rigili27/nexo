from ..paths import IS_WINDOWS
from .base import Platform


def get_platform() -> Platform:
    if IS_WINDOWS:
        from .windows import WindowsPlatform

        return WindowsPlatform()
    from .linux import LinuxPlatform

    return LinuxPlatform()
