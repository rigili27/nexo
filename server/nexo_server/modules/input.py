"""Mouse y teclado remotos con pynput (Linux X11 y Windows)."""
from .base import ActionError, Module, action

SPECIAL_KEYS = {
    "enter", "backspace", "delete", "esc", "tab", "space", "up", "down", "left", "right",
    "home", "end", "page_up", "page_down", "f5", "f11",
}
MODIFIERS = {"ctrl", "alt", "shift", "cmd"}


class InputModule(Module):
    name = "input"

    def __init__(self, platform):
        super().__init__(platform)
        self._mouse = None
        self._keyboard = None

    def _controllers(self):
        if self._mouse is None:
            try:
                from pynput import keyboard, mouse
            except Exception as exc:  # p.ej. sin sesión gráfica (DISPLAY)
                raise ActionError(f"no hay acceso a la sesión gráfica: {exc}") from exc
            self._mouse = mouse.Controller()
            self._keyboard = keyboard.Controller()
        return self._mouse, self._keyboard

    @action
    def move(self, dx: float, dy: float) -> None:
        mouse, _ = self._controllers()
        mouse.move(int(round(dx)), int(round(dy)))

    @action
    def click(self, button: str = "left", count: int = 1) -> None:
        from pynput.mouse import Button

        mouse, _ = self._controllers()
        btn = {"left": Button.left, "right": Button.right, "middle": Button.middle}.get(button)
        if btn is None:
            raise ActionError(f"botón desconocido: {button}")
        mouse.click(btn, max(1, min(3, int(count))))

    @action
    def scroll(self, dx: float = 0, dy: float = 0) -> None:
        mouse, _ = self._controllers()
        mouse.scroll(int(dx), int(dy))

    @action
    def type_text(self, text: str) -> None:
        _, kb = self._controllers()
        kb.type(text[:2000])

    @action
    def key(self, key: str, modifiers: list[str] | None = None) -> None:
        """Tecla especial o combinación, p.ej. key='c', modifiers=['ctrl']."""
        from pynput.keyboard import Key

        _, kb = self._controllers()
        mods = [m for m in (modifiers or []) if m in MODIFIERS]
        if key in SPECIAL_KEYS:
            target = getattr(Key, key)
        elif len(key) == 1:
            target = key
        else:
            raise ActionError(f"tecla desconocida: {key}")
        pressed = [getattr(Key, m) for m in mods]
        for m in pressed:
            kb.press(m)
        try:
            kb.press(target)
            kb.release(target)
        finally:
            for m in reversed(pressed):
                kb.release(m)
