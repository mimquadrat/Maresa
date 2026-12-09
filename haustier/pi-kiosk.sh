#!/bin/bash
# =====================================================================
#  Maresas Haustier – Kiosk-Setup für Raspberry Pi (getestet für 3B+)
#  Voraussetzung: Raspberry Pi OS MIT Desktop, WLAN/LAN eingerichtet.
#
#  Auf dem Pi ausführen (als normaler Benutzer, nicht als root):
#    curl -sL https://maresa.mehringer.de/haustier/pi-kiosk.sh | bash
#
#  Danach neu starten – das Spiel startet automatisch im Vollbild.
#  Beenden:  Alt+F4  (oder per SSH: pkill chromium)
#  Abschalten des Autostarts:  bash ~/.local/bin/maresa-kiosk.sh --remove
# =====================================================================
set -e
URL="${1:-https://maresa.mehringer.de/haustier/}"

if [ "$(id -u)" = "0" ]; then echo "Bitte als normaler Benutzer starten (nicht mit sudo)."; exit 1; fi

echo "▶ Pakete installieren (Emoji-Schrift, Sprachausgabe) …"
sudo apt-get update
sudo apt-get install -y fonts-noto-color-emoji speech-dispatcher espeak-ng

# Chromium finden (heißt je nach OS-Version chromium-browser oder chromium)
BR="$(command -v chromium-browser || command -v chromium || true)"
if [ -z "$BR" ]; then
  sudo apt-get install -y chromium-browser || sudo apt-get install -y chromium
  BR="$(command -v chromium-browser || command -v chromium)"
fi
echo "  Chromium: $BR"

echo "▶ Desktop mit Auto-Login, Bildschirmschoner aus …"
sudo raspi-config nonint do_boot_behaviour B4 || true   # Desktop, automatisch angemeldet
sudo raspi-config nonint do_blanking 1 || true         # 1 = Bildschirm nie abschalten

echo "▶ Startskript schreiben …"
mkdir -p "$HOME/.local/bin"
cat > "$HOME/.local/bin/maresa-kiosk.sh" <<EOF
#!/bin/bash
# Startet Maresas Haustier im Vollbild (wird beim Login automatisch aufgerufen)
if [ "\$1" = "--remove" ]; then
  rm -f "\$HOME/.config/autostart/maresa-kiosk.desktop"
  [ -f "\$HOME/.config/labwc/autostart" ] && sed -i '/maresa-kiosk/d' "\$HOME/.config/labwc/autostart"
  echo "Autostart entfernt."; exit 0
fi
exec 9>/tmp/maresa-kiosk.lock; flock -n 9 || exit 0      # nur einmal starten
sleep 6
xset s off -dpms 2>/dev/null; xset s noblank 2>/dev/null
# „Chromium wurde nicht richtig beendet“-Hinweis unterdrücken
PREF="\$HOME/.config/chromium/Default/Preferences"
[ -f "\$PREF" ] && sed -i 's/"exited_cleanly":false/"exited_cleanly":true/; s/"exit_type":"[^"]*"/"exit_type":"Normal"/' "\$PREF"
# bis das Netz da ist warten (max. 60 s)
for i in \$(seq 1 30); do curl -s -o /dev/null --max-time 3 "$URL" && break; sleep 2; done
exec "$BR" --kiosk --noerrdialogs --disable-infobars --disable-session-crashed-bubble \\
  --autoplay-policy=no-user-gesture-required --enable-speech-dispatcher \\
  --overscroll-history-navigation=0 --disable-pinch --check-for-update-interval=31536000 \\
  "$URL"
EOF
chmod +x "$HOME/.local/bin/maresa-kiosk.sh"

echo "▶ Autostart eintragen …"
mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/maresa-kiosk.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Maresas Haustier
Exec=$HOME/.local/bin/maresa-kiosk.sh
X-GNOME-Autostart-enabled=true
EOF
# Neuere Pi-OS-Versionen nutzen Wayland/labwc – dort zusätzlich eintragen
if [ -d /etc/xdg/labwc ] || [ -d "$HOME/.config/labwc" ]; then
  mkdir -p "$HOME/.config/labwc"
  grep -q maresa-kiosk "$HOME/.config/labwc/autostart" 2>/dev/null || echo "$HOME/.local/bin/maresa-kiosk.sh &" >> "$HOME/.config/labwc/autostart"
fi

echo ""
echo "✅ Fertig! Jetzt neu starten:  sudo reboot"
echo "   Tipp: Ist am TV der Rand abgeschnitten → sudo raspi-config → Display Options → Overscan"
