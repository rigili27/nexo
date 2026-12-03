from .base import ActionError, Module
from .input import InputModule
from .launcher import LauncherModule
from .system import SystemModule

# Fases futuras: agregar acá PetModule (mascota/IA) y HomeModule (domótica).
MODULE_CLASSES: list[type[Module]] = [SystemModule, LauncherModule, InputModule]


def load_modules(platform) -> dict[str, Module]:
    return {cls.name: cls(platform) for cls in MODULE_CLASSES}


__all__ = ["ActionError", "Module", "load_modules"]
