#!/usr/bin/env bash
# Instala el agente Nexo en Linux y lo arranca solo al iniciar sesión.
# Uso:  bash install/linux/instalar.sh      (desde la carpeta server/)
set -euo pipefail

SERVER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LAUNCHER="$HOME/.local/bin/nexo-agent"
AUTOSTART="$HOME/.config/autostart/nexo.desktop"

echo "→ Creando entorno de Python en $SERVER_DIR/.venv"
python3 -m venv "$SERVER_DIR/.venv"
"$SERVER_DIR/.venv/bin/pip" install -q --upgrade pip
"$SERVER_DIR/.venv/bin/pip" install -q -r "$SERVER_DIR/requirements.txt"

echo "→ Creando el lanzador $LAUNCHER"
mkdir -p "$(dirname "$LAUNCHER")" "$HOME/.cache"
cat > "$LAUNCHER" <<EOF
#!/usr/bin/env bash
cd "$SERVER_DIR"
exec "$SERVER_DIR/.venv/bin/python" -m nexo_server "\$@" >> "\$HOME/.cache/nexo.log" 2>&1
EOF
chmod +x "$LAUNCHER"

# Se usa el autoarranque de la sesión gráfica (y no systemd) para que el agente
# tenga acceso a la pantalla, el audio y el mouse del usuario.
echo "→ Activando el inicio automático ($AUTOSTART)"
mkdir -p "$(dirname "$AUTOSTART")"
cat > "$AUTOSTART" <<EOF
[Desktop Entry]
Type=Application
Name=Nexo
Comment=Agente para controlar la PC desde el teléfono
Exec=$LAUNCHER
X-GNOME-Autostart-enabled=true
NoDisplay=false
EOF

if ! command -v playerctl >/dev/null; then
  echo
  echo "ℹ  Recomendado: 'sudo apt install playerctl' para ver qué tema está sonando en la app."
fi
if command -v ufw >/dev/null && sudo -n ufw status 2>/dev/null | grep -q "Status: active"; then
  echo "ℹ  Tenés el firewall ufw activo. Abrí el puerto con:"
  echo "   sudo ufw allow from 192.168.0.0/16 to any port 8765 proto tcp && sudo ufw allow 5353/udp"
fi

echo
echo "✔ Listo. Para arrancarlo ahora sin reiniciar la sesión:  $LAUNCHER &"
echo "  El log queda en ~/.cache/nexo.log (ahí también aparece el PIN)."
