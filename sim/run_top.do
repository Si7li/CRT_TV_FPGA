# ============================================================
# Simulation de la demo carte Nexys 3 (TOP_NEXYS3), DCM contourne
# Lancer depuis le dossier TV_VGA/sim/ :  do run_top.do
# (environ 140 ms simulees : compter une a quelques minutes)
# ============================================================
# en ligne de commande, une erreur arrete ModelSim au lieu d'attendre au prompt
if {[batch_mode]} {
    onerror {quit -f -code 1}
}

do compile.do

vcom -93 ../fpga/src/vga_mire.vhd
vcom -93 ../fpga/src/anti_rebond.vhd
vcom -93 ../fpga/src/afficheur_7seg.vhd
vcom -93 ../fpga/src/image_rom.vhd
vcom -93 ../fpga/src/repetition.vhd
vcom -93 ../fpga/src/top_nexys3.vhd
vcom -93 ../tb/tb_top_nexys3.vhd

vsim -quiet work.TB_TOP_NEXYS3
if {![batch_mode]} {
    add wave /tb_top_nexys3/*
}
run -all

if {[batch_mode]} {
    quit -f
}
