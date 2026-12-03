"""Uso:  python -m nexo_server [--port 8765] [--name "Mi PC"] [--revoke] [--config]"""
import argparse
import logging
import sys

import uvicorn


def main() -> None:
    parser = argparse.ArgumentParser(prog="nexo", description="Agente de PC para la app Nexo")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--name", help="nombre que se ve en la app (por defecto, el de la PC)")
    parser.add_argument("--revoke", action="store_true", help="desvincula todos los teléfonos y sale")
    parser.add_argument("--config", action="store_true", help="muestra dónde está config.yaml y sale")
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args()

    from .paths import config_dir

    log_kwargs = {}
    if sys.stdout is None or sys.stderr is None:  # pythonw / .exe sin consola
        log_kwargs["filename"] = str(config_dir() / "nexo.log")
    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO,
                        format="%(asctime)s %(levelname)-7s %(message)s", datefmt="%H:%M:%S",
                        **log_kwargs)
    logging.getLogger("uvicorn").setLevel(logging.WARNING)

    from . import main as server
    from .modules.launcher import config_path

    if args.revoke:
        server.auth.revoke_all()
        print("Listo: todos los teléfonos quedaron desvinculados.")
        return
    if args.config:
        print(config_path())
        return

    server.settings.port = args.port
    if args.name:
        server.settings.name = args.name
    config_path()  # crea la configuración inicial si no existe
    logging.info("Nexo escuchando en el puerto %d. Abrí la app en el teléfono (misma WiFi).", args.port)
    # log_config=None: uvicorn usa nuestro logging (su config por defecto falla sin consola)
    uvicorn.run(server.app, host="0.0.0.0", port=args.port, log_config=None)


if __name__ == "__main__":
    main()
