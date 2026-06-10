#!/usr/bin/env bash
#
# build_fab.sh -- erzeugt Gerber- + Bohrdaten mit injiziertem Git-Hash
#                 und packt alles in ein JLCPCB-faehiges ZIP.
# Aufruf aus Git Bash, im Projektordner:  bash build_fab.sh
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Konfiguration  -- nur diese drei Zeilen anpassen
# ---------------------------------------------------------------------------
KICAD_CLI="/c/Program Files/KiCad/9.0/bin/kicad-cli.exe"   # ggf. Version pruefen
PCB="Displayplatine.kicad_pcb"                                # dein PCB-Dateiname
OUTDIR="fab"                                                # Zielordner
# ---------------------------------------------------------------------------

# Explizite Layer-Liste fuer JLCPCB (2-lagig).
# Bei 4 Lagen ergaenzen:  ...,In1.Cu,In2.Cu,...
# WICHTIG: Edge.Cuts MUSS dabei sein -> Boardkontur + Aussparungen.
LAYERS="F.Cu,B.Cu,F.Paste,B.Paste,F.Silkscreen,B.Silkscreen,F.Mask,B.Mask,Edge.Cuts"

GERBER_DIR="$OUTDIR/gerber"

# Kurz-Hash; "-dirty" wird angehaengt, falls uncommittete Aenderungen vorliegen
HASH=$(git describe --always --dirty --abbrev=7)
echo "==> Git hash: $HASH"

# Sauberer Start
rm -rf "$GERBER_DIR"
mkdir -p "$GERBER_DIR"

# --- Gerber (Hash via -D in Silkscreen ${GIT_HASH}; Layer explizit inkl. Edge.Cuts) ---
echo "==> Exportiere Gerber ..."
"$KICAD_CLI" pcb export gerbers \
  -D GIT_HASH="$HASH" \
  --layers "$LAYERS" \
  -o "$GERBER_DIR/" \
  "$PCB"

# --- Bohrdaten (Excellon, mm, absolute origin, PTH+NPTH zusammengefuehrt) ---
echo "==> Exportiere Bohrdaten ..."
"$KICAD_CLI" pcb export drill \
  --format excellon --excellon-units mm --drill-origin absolute \
  -o "$GERBER_DIR/" \
  "$PCB"

# --- Verpacken fuer JLCPCB (Dateien liegen flach im ZIP-Root) ---
ZIP="$OUTDIR/${PCB%.kicad_pcb}-${HASH}.zip"
echo "==> Packe $ZIP ..."
rm -f "$ZIP"
if command -v zip >/dev/null 2>&1; then
  ( cd "$GERBER_DIR" && zip -r -q -X "../../$ZIP" . )
else
  powershell.exe -NoProfile -Command "Compress-Archive -Path '$GERBER_DIR/*' -DestinationPath '$ZIP' -Force"
fi

# --- Ungezippten Gerber-Ordner loeschen (nur wenn ZIP wirklich existiert) ---
if [ -f "$ZIP" ]; then
  rm -rf "$GERBER_DIR"
  echo "==> Ungezippter Ordner geloescht."
else
  echo "!! ZIP wurde nicht erstellt -- Gerber-Ordner bleibt zur Kontrolle erhalten." >&2
  exit 1
fi

# --- Optional: Pick & Place (zum Aktivieren einkommentieren) ---
# echo "==> Exportiere Pick & Place ..."
# "$KICAD_CLI" pcb export pos \
#   --format csv --units mm --side both \
#   -o "$OUTDIR/${PCB%.kicad_pcb}-pos.csv" \
#   "$PCB"

echo "==> Fertig. JLCPCB-ZIP: $ZIP"