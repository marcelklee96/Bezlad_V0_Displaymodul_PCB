#!/usr/bin/env bash
#
# build_assembly.sh -- Erzeugt BOM und CPL (Pick & Place) für JLCPCB
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Konfiguration
# ---------------------------------------------------------------------------
KICAD_CLI="/c/Program Files/KiCad/9.0/bin/kicad-cli.exe"
SCH="Displayplatine.kicad_sch"             # Dein Schaltplan
PCB="Displayplatine.kicad_pcb"             # Dein PCB
OUTDIR="fab"                                      # Zielordner
# ---------------------------------------------------------------------------

mkdir -p "$OUTDIR"
RAW_BOM="$OUTDIR/BOM_raw.csv"
FINAL_BOM="$OUTDIR/BOM_JLCSMT.csv"

# --- 1. BOM exportieren ---
echo "==> Exportiere BOM für JLCPCB ..."
"$KICAD_CLI" sch export bom \
  --fields "MP-China,Reference,Footprint,LCSC Part" \
  --labels "Comment,Designator,Footprint,JLCPCB Part #" \
  --group-by "MP-China,Footprint,LCSC Part" \
  --exclude-dnp \
  -o "$RAW_BOM" \
  "$SCH"

# Verbessertes Python-Skript zum Entpacken der Referenzen
echo "==> Formatiere BOM Designators (entferne Bindestrich-Gruppierungen) ..."
python -c '
import csv
import re

def expand_refs(ref_str):
    # Entfernt überschüssige Leerzeichen und teilt am Komma
    parts = [p.strip() for p in ref_str.split(",")]
    expanded_parts = []
    
    for part in parts:
        if "-" in part:
            # Sucht Muster wie R1-R4 oder C10-C12
            match = re.match(r"([A-Za-z]+)(\d+)-([A-Za-z]+)?(\d+)", part)
            if match:
                prefix = match.group(1)
                start = int(match.group(2))
                end = int(match.group(4))
                # Generiert die Liste der Einzelkomponenten
                expanded = ",".join(f"{prefix}{i}" for i in range(start, end + 1))
                expanded_parts.append(expanded)
            else:
                expanded_parts.append(part)
        else:
            expanded_parts.append(part)
            
    # Verbindet alle Teile wieder mit einem Komma
    return ",".join(expanded_parts)

with open("'"$RAW_BOM"'", "r", encoding="utf-8") as infile, open("'"$FINAL_BOM"'", "w", encoding="utf-8", newline="") as outfile:
    reader = csv.DictReader(infile, delimiter=",")
    # Quote_minimal sorgt dafür, dass Listen mit Kommas automatisch in " " gesetzt werden
    writer = csv.DictWriter(outfile, fieldnames=reader.fieldnames, delimiter=",", quoting=csv.QUOTE_MINIMAL)
    writer.writeheader()
    for row in reader:
        if "Designator" in row and row["Designator"]:
            row["Designator"] = expand_refs(row["Designator"])
        writer.writerow(row)
'
rm -f "$RAW_BOM"

# --- 2. CPL (Pick & Place) exportieren ---
echo "==> Exportiere CPL (Pick & Place) für JLCPCB ..."
RAW_CPL="$OUTDIR/CPL_raw.csv"
FINAL_CPL="$OUTDIR/CPL_JLCSMT.csv"

"$KICAD_CLI" pcb export pos \
  --format csv --units mm --side both \
  -o "$RAW_CPL" \
  "$PCB"

echo "==> Passe CPL-Header für JLCPCB an ..."
sed '1s/.*/Designator,Value,Footprint,Mid X,Mid Y,Rotation,Layer/' "$RAW_CPL" > "$FINAL_CPL"
rm -f "$RAW_CPL"

echo "==> Fertig! Assembly-Dateien für JLCPCB wurden erstellt:"
echo "    BOM: $FINAL_BOM"
echo "    CPL: $FINAL_CPL"