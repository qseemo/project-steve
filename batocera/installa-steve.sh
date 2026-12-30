#!/bin/bash
# Installa Project STEVE su Batocera, nella sezione PORTS.
# Uso, via SSH sul portatile:  bash /percorso/di/installa-steve.sh   (con STEVE.x86_64 nella stessa cartella)
set -e
S="$(dirname "$(readlink -f "$0")")"
D=/userdata/roms/ports/STEVE
if [ ! -f "$S/STEVE.x86_64" ]; then
  echo "Non trovo STEVE.x86_64 accanto a questo script."; exit 1
fi
mkdir -p "$D"
cp "$S/STEVE.x86_64" "$D/STEVE.x86_64"
chmod +x "$D/STEVE.x86_64"
cat > /userdata/roms/ports/STEVE.sh <<'EOS'
#!/bin/bash
# Project STEVE a schermo intero, per il controller (--tv)
cd /userdata/roms/ports/STEVE
./STEVE.x86_64 -- --tv
EOS
chmod +x /userdata/roms/ports/STEVE.sh
sync
echo "FATTO. In EmulationStation: START > Impostazioni giochi > Aggiorna liste giochi. STEVE e' in PORTS."
echo "STEVE trova da solo le ROM in /userdata/roms e usa gli emulatori di Batocera."
