"""Base de los módulos (plugins) del agente.

Para agregar un módulo nuevo (p.ej. 'pet' o 'home'): crear una subclase de
Module, decorar sus métodos con @action y registrarla en modules/__init__.py.
"""
import asyncio
import inspect
from typing import Any, Callable


class ActionError(Exception):
    """Error que se le muestra al usuario en la app."""


def action(func: Callable) -> Callable:
    func._nexo_action = True
    return func


class Module:
    name = "base"

    def __init__(self, platform):
        self.platform = platform
        self._actions = {
            n: getattr(self, n)
            for n, m in inspect.getmembers(type(self), inspect.isfunction)
            if getattr(m, "_nexo_action", False)
        }

    @property
    def actions(self) -> list[str]:
        return sorted(self._actions)

    async def handle(self, name: str, params: dict) -> Any:
        method = self._actions.get(name)
        if method is None:
            raise ActionError(f"acción desconocida: {self.name}.{name}")
        if inspect.iscoroutinefunction(method):
            return await method(**params)
        # las llamadas al sistema son bloqueantes: van a un hilo
        return await asyncio.to_thread(method, **params)

    async def state(self) -> dict:
        """Estado que se empuja periódicamente a la app (opcional)."""
        return {}
