# ============================================================
# DEMO : toutes les simulations, une par une, avec leurs
# chronogrammes deja zoomes sur la partie interessante.
#
# Lancer depuis le dossier TV_VGA/sim/ :  do demo.do
# Apres chaque bloc, ModelSim s'arrete (VSIM(paused)>) :
#   resume  -> bloc suivant
#   abort   -> arreter la demo
# ============================================================
quietly catch {quit -sim}
do compile.do
source vagues.tcl

# un bloc de la demo : testbench, zoom (debut fin, ou "full"), explications
proc etape {num tb zoom textes} {
    quietly catch {quit -sim}
    vsim -quiet work.$tb
    vagues $tb
    run -all
    if {$zoom eq "full"} {
        wave zoom full
    } else {
        eval wave zoom range $zoom
    }
    echo ""
    echo "================================================================"
    echo " $num  $tb"
    echo "================================================================"
    foreach t $textes { echo "  $t" }
    echo ""
    echo "  -> taper  resume  pour le bloc suivant (abort pour arreter)"
    echo ""
}

etape "1/6" TB_MATRICAGE {0 1200ns} {
    "R, G, B entrent ; Y, R-Y, B-Y sortent 3 coups d'horloge plus tard."
    "Y = (77 R + 150 V + 29 B) / 256. 5000 pixels verifies."
}
if {![batch_mode]} { pause }

etape "2/6" TB_CONVERSION_NB {1200ns 3200ns} {
    "Quand nb_en passe a 1 : ro = go = bo (gris). A 0 : la couleur revient."
}
if {![batch_mode]} { pause }

etape "3/6" TB_PLL_NUM {0 3ms} {
    "Debut : la phase du VCO (dent de scie) se cale, locked passe a 1."
    "Zoomer sur une ligne (64 us) : xor_out a 50 % = verrouille."
    "Vers la fin : 10 synchros manquantes, le tick continue (volant)."
}
if {![batch_mode]} { pause }

etape "4/6" TB_DETECT_SYNCHRO full {
    "Selectionner e_hp, e_hw, e_hm, e_vp ou e_vm puis Tab : saut au defaut."
    "Chaque defaut injecte est detecte, aucune fausse alarme au debut."
}
if {![batch_mode]} { pause }

etape "5/6" TB_DETECT_BURST {120us 400us} {
    "Courbe video : synchro, burst (petite oscillation), puis image."
    "burst_l = 1 sur chaque ligne couleur ; color attend 4 lignes."
}
if {![batch_mode]} { pause }

etape "6/6" TB_DETECT_CONTOURS full {
    "Luminance -> flou 3x3 -> Sobel (gx, gy) -> force du contour."
    "Chaque pixel est compare a un modele de reference."
}

echo "Fin de la demo."
if {[batch_mode]} {
    quit -f
}
