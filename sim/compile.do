# ============================================================
# Compilation de tous les fichiers VHDL du projet TV_VGA
# Lancer depuis le dossier TV_VGA/sim/ :  do compile.do
# ============================================================
vlib work
vmap work work

vcom -93 ../src/matricage.vhd
vcom -93 ../src/conversion_nb.vhd
vcom -93 ../src/comparateur_xor.vhd
vcom -93 ../src/filtre_boucle.vhd
vcom -93 ../src/vco_num.vhd
vcom -93 ../src/pll_numerique.vhd
vcom -93 ../src/detect_synchro.vhd
vcom -93 ../src/detect_burst.vhd
vcom -93 ../src/fenetre_3x3.vhd
vcom -93 ../src/detect_contours.vhd

vcom -93 ../tb/tb_matricage.vhd
vcom -93 ../tb/tb_conversion_nb.vhd
vcom -93 ../tb/tb_pll_numerique.vhd
vcom -93 ../tb/tb_detect_synchro.vhd
vcom -93 ../tb/tb_detect_burst.vhd
vcom -93 ../tb/tb_detect_contours.vhd

echo "Compilation terminee."
