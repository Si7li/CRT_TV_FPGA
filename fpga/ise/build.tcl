# Construit le fichier de programmation (synthese -> placement/routage -> .bit)
# A lancer depuis fpga/ise apres create_project.tcl :
#   source /opt/Xilinx/14.7/ISE_DS/settings64.sh
#   xtclsh build.tcl
# Resultat : fpga/ise/TOP_NEXYS3.bit
#
# Tout est refait a chaque fois (-force rerun_all) : ISE ne voit pas
# qu'une nouvelle image a ete ecrite dans fpga/src/image_rom.txt.

project open TV_VGA_nexys3.xise
process run "Generate Programming File" -force rerun_all
puts "Etat : [process get "Generate Programming File" status]"
project close
