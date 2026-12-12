# ============================================================
# Compile et lance les 6 testbenches, resultats dans le Transcript
# Lancer depuis le dossier TV_VGA/sim/ :  do run_all.do
# (ou en ligne de commande : vsim -c -do run_all.do)
# ============================================================
# en ligne de commande, une erreur arrete ModelSim au lieu d'attendre au prompt
if {[batch_mode]} {
    onerror {quit -f -code 1}
}

do compile.do

foreach tb {TB_MATRICAGE TB_CONVERSION_NB TB_DETECT_SYNCHRO TB_DETECT_BURST TB_DETECT_CONTOURS TB_PLL_NUM} {
    vsim -quiet work.$tb
    run -all
    quit -sim
}

echo "Simulations terminees."

# ne ferme ModelSim qu'en mode ligne de commande
if {[batch_mode]} {
    quit -f
}
