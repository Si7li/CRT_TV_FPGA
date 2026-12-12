#!/usr/bin/env bash
# ============================================================
# Programme la Nexys 3 avec fpga/ise/TOP_NEXYS3.bit (Digilent Adept)
# Carte branchee sur le port USB PROG et allumee :  ./programmer.sh
# (configuration volatile : a refaire apres chaque coupure)
# ============================================================
set -e
cd "$(dirname "$0")"
BIT=ise/TOP_NEXYS3.bit

if [ ! -f "$BIT" ]; then
    echo "Pas de $BIT : lancer d'abord la construction (voir ise/build.tcl)."
    exit 1
fi

echo "Recherche de la carte..."
djtgcfg enum
DEV=$(djtgcfg enum | sed -n 's/^Device: *//p' | head -n 1)
if [ -z "$DEV" ]; then
    echo "Aucune carte trouvee : verifier le cable USB (port PROG) et l'interrupteur POWER."
    exit 1
fi

echo "Programmation de $DEV avec $BIT..."
djtgcfg prog -d "$DEV" -i 0 -f "$BIT"
