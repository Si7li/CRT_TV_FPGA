# ============================================================
# Compile, lance UN testbench et affiche ses chronogrammes
# (signaux choisis pour la demo, au bon format)
# Usage (depuis TV_VGA/sim/) :  do voir.do TB_DETECT_BURST
#   TB_MATRICAGE  TB_CONVERSION_NB  TB_PLL_NUM
#   TB_DETECT_SYNCHRO  TB_DETECT_BURST  TB_DETECT_CONTOURS
# Astuce : selectionner un signal puis Tab / Shift+Tab pour aller
# a son front suivant / precedent.
# ============================================================
if {$argc < 1} {
    echo "Usage : do voir.do <NOM_DU_TESTBENCH>"
    return
}
set tb $1

quietly catch {quit -sim}
do compile.do
vsim -quiet work.$tb

source vagues.tcl
vagues $tb

run -all
wave zoom full
