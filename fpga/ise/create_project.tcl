# Cree le projet ISE de la demo TV_VGA pour la Nexys 3.
#
# A lancer depuis le dossier fpga/ise (cree TV_VGA_nexys3.xise ici) :
#   source /opt/Xilinx/14.7/ISE_DS/settings64.sh
#   cd fpga/ise && xtclsh create_project.tcl
# Puis ouvrir fpga/ise/TV_VGA_nexys3.xise dans ISE Project Navigator,
# ou tout construire en ligne de commande : xtclsh build.tcl

project new TV_VGA_nexys3.xise

# La puce de la Nexys 3 : Spartan-6 XC6SLX16, boitier CSG324.
# Vitesse -2 (la plus lente) : si le timing passe en -2, il passe aussi en -3.
project set family "Spartan6"
project set device "xc6slx16"
project set package "csg324"
project set speed "-2"
project set "Preferred Language" "VHDL"

# Blocs du projet (src/)
xfile add "../../src/matricage.vhd"
xfile add "../../src/conversion_nb.vhd"
xfile add "../../src/comparateur_xor.vhd"
xfile add "../../src/filtre_boucle.vhd"
xfile add "../../src/vco_num.vhd"
xfile add "../../src/pll_numerique.vhd"
xfile add "../../src/detect_synchro.vhd"
xfile add "../../src/detect_burst.vhd"
xfile add "../../src/fenetre_3x3.vhd"
xfile add "../../src/detect_contours.vhd"

# Demo carte (fpga/src/)
xfile add "../src/vga_mire.vhd"
xfile add "../src/anti_rebond.vhd"
xfile add "../src/afficheur_7seg.vhd"
xfile add "../src/image_rom.vhd"
xfile add "../src/repetition.vhd"
xfile add "../src/top_nexys3.vhd"

# Broches et timing
xfile add "../nexys3.ucf"

project set top "Structurelle" "TOP_NEXYS3"
project save
project close

# La carte est programmee en JTAG (Adept / iMPACT) : le FPGA doit
# demarrer sur l'horloge JTAG. (Ce reglage ne tient qu'apres avoir
# sauve puis rouvert le projet.)
project open TV_VGA_nexys3.xise
project set "FPGA Start-Up Clock" "JTAG Clock" -process "Generate Programming File"
puts "FPGA Start-Up Clock: [project get "FPGA Start-Up Clock" -process "Generate Programming File"]"
project save
project close
