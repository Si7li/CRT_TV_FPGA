# ============================================================
# Listes de signaux pour chaque testbench (au bon format),
# utilisees par voir.do et demo.do :  vagues TB_PLL_NUM
# ============================================================
proc vagues {tb} {
    switch $tb {
        TB_MATRICAGE {
            set p /tb_matricage
            add wave -divider "Entree RGB"
            add wave -radix unsigned $p/r $p/g $p/b
            add wave -divider "Sortie (3 clk plus tard)"
            add wave -radix unsigned $p/y
            add wave -radix decimal  $p/ry $p/by
            add wave -divider "Synchro alignee"
            add wave $p/clk $p/de $p/de_o
        }
        TB_CONVERSION_NB {
            set p /tb_conversion_nb
            add wave $p/clk
            add wave -divider "Mode (1 = noir et blanc)"
            add wave $p/nb_en
            add wave -divider "Entree"
            add wave -radix unsigned $p/r $p/g $p/b
            add wave -divider "Sortie (R = V = B en N/B)"
            add wave -radix unsigned $p/ro $p/go $p/bo
        }
        TB_PLL_NUM {
            set p /tb_pll_num
            add wave -label "Horloge (27 MHz)"              $p/clk
            add wave -divider "ENTREE ET SORTIE : EN PHASE une fois verrouillee"
            add wave -label "Entree : reference (synchro)"  $p/ref
            add wave -label "Entree mise en forme 50%"      $p/ref_sq
            add wave -label "SORTIE PLL (pll_out)"          $p/sortie
            add wave -label "Verrouillee"                   $p/locked
            add wave -divider "Interieur : comparateur XOR (VCO a 90 deg)"
            add wave -label "Oscillateur local (VCO)"       $p/vco_out
            add wave -label "XOR (comparateur de phase)"    $p/xor_out
            # le reste, replie dans un groupe "Details"
            set g "Details"
            add wave -group $g -label "Commande du VCO" -format analog-step -height 60 -min 9600 -max 9800 -radix unsigned $p/DUT/s_ftw
            add wave -group $g -label "Tick (debut de ligne)" $p/tick
            add wave -group $g -label "Phase du VCO" -format analog-step -height 60 -min 0 -max 16777215 -radix unsigned $p/phase
            add wave -group $g -label "Erreur de phase (PLL)" -radix decimal $p/perr
            add wave -group $g -label "Decalage reel entree/sortie" $p/ofs_s
            add wave -group $g -label "Nombre de ticks" -radix unsigned $p/tick_cnt
        }
        TB_DETECT_SYNCHRO {
            set p /tb_detect_synchro
            add wave -divider "Synchros (actives bas)"
            add wave $p/hsync $p/vsync
            add wave -divider "Defauts detectes"
            add wave $p/e_hp $p/e_hw $p/e_hm $p/e_vp $p/e_vm
            add wave -divider "Bilan"
            add wave $p/ok
            add wave -radix unsigned $p/err_count
        }
        TB_DETECT_BURST {
            set p /tb_detect_burst
            add wave -divider "Video composite"
            add wave $p/hsync
            add wave -format analog-step -height 100 -min 0 -max 128 -radix unsigned $p/video
            add wave -divider "Fenetre (clk depuis hsync, 151..212)"
            add wave -radix unsigned $p/DUT/cnt
            add wave -divider "Criteres : oscillations et amplitude"
            add wave -radix unsigned $p/DUT/revs
            add wave -radix unsigned $p/amp
            add wave -divider "Verdict de la ligne"
            add wave $p/line_done $p/burst_l
            add wave -divider "Filtre 4 lignes -> decision (couleur)"
            add wave -radix unsigned $p/DUT/on_cnt $p/DUT/off_cnt
            add wave $p/color
        }
        TB_DETECT_CONTOURS {
            set p /tb_detect_contours
            add wave $p/clk
            add wave -divider "Entree (luminance)"
            add wave $p/de
            add wave -format analog-step -height 60 -min 0 -max 255 -radix unsigned $p/y_in
            add wave -divider "Flou 3x3"
            add wave -radix unsigned $p/DUT/flou
            add wave -divider "Sobel"
            add wave -radix decimal $p/DUT/gx $p/DUT/gy
            add wave -divider "Sortie (5 clk plus tard)"
            add wave -radix unsigned $p/seuil
            add wave $p/de_o
            add wave -format analog-step -height 60 -min 0 -max 255 -radix unsigned $p/cont
            add wave -radix unsigned $p/bord
        }
        default {
            add wave /[string tolower $tb]/*
        }
    }
}
