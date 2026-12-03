"""Emparejamiento por PIN y tokens de dispositivo."""
import json
import secrets
import threading
import time
from pathlib import Path

PIN_TTL_SECONDS = 120
MAX_PIN_ATTEMPTS = 5


class AuthStore:
    def __init__(self, path: Path):
        self.path = path
        self._lock = threading.Lock()
        self._tokens: dict[str, dict] = {}
        self._pin: str | None = None
        self._pin_expires = 0.0
        self._pin_attempts = 0
        self._load()

    # ---- tokens ----
    def _load(self) -> None:
        if self.path.exists():
            try:
                self._tokens = json.loads(self.path.read_text("utf-8"))
            except (OSError, ValueError):
                self._tokens = {}

    def _save(self) -> None:
        self.path.write_text(json.dumps(self._tokens, indent=2), "utf-8")
        try:
            self.path.chmod(0o600)
        except OSError:
            pass

    def is_valid(self, token: str | None) -> bool:
        if not token:
            return False
        with self._lock:
            return any(secrets.compare_digest(token, t) for t in self._tokens)

    def devices(self) -> list[dict]:
        return [{"device": v["device"], "created": v["created"]} for v in self._tokens.values()]

    def revoke_all(self) -> None:
        with self._lock:
            self._tokens = {}
            self._save()

    # ---- PIN ----
    def new_pin(self) -> str:
        with self._lock:
            self._pin = f"{secrets.randbelow(1_000_000):06d}"
            self._pin_expires = time.time() + PIN_TTL_SECONDS
            self._pin_attempts = 0
            return self._pin

    def pair(self, pin: str, device: str) -> str | None:
        """Devuelve un token nuevo si el PIN es correcto, o None."""
        with self._lock:
            if not self._pin or time.time() > self._pin_expires:
                return None
            self._pin_attempts += 1
            if not secrets.compare_digest(pin.strip(), self._pin):
                if self._pin_attempts >= MAX_PIN_ATTEMPTS:
                    self._pin = None
                return None
            self._pin = None
            token = secrets.token_urlsafe(32)
            self._tokens[token] = {"device": device[:64], "created": int(time.time())}
            self._save()
            return token
