# CRT_TV_FPGA : traitement video TV / VGA en VHDL sur Nexys 3

Blocs de traitement d'un signal video (PLL de ligne, matricage, conversion
noir et blanc, detection de defauts de synchro, detection du burst couleur,
detection de contours), ecrits en VHDL-93, verifies sous ModelSim et
demontres sur une carte Digilent Nexys 3 (Spartan-6) avec un ecran VGA.

<p align="center">
  <img src="docs/demo.gif" alt="Demonstration sur la Nexys 3 : photo, contours, reglage du seuil, inversion" width="300">
</p>

Dans la video : la photo en noir et blanc, puis les contours (SW4), le seuil
regle aux boutons et affiche sur les 7 segments, le mode tout ou rien (SW5)
et l'inversion (SW6).

## Blocs realises

| Bloc | Fichier | Role |
|---|---|---|
| Matricage | `src/matricage.vhd` | R, G, B vers Y = 0.30 R + 0.59 G + 0.11 B, R-Y et B-Y (pipeline 3 etages) |
| Conversion N/B | `src/conversion_nb.vhd` | Remplace R, G, B par Y quand elle est activee |
| PLL (XOR + VCO) | `src/pll_numerique.vhd` | PLL de ligne : comparateur XOR, filtre PI, VCO numerique. La sortie `pll_out` est en phase avec la synchro d'entree une fois verrouillee |
| Comparateur XOR | `src/comparateur_xor.vhd` | Mise en forme de la reference (carre 50 %) et XOR avec le VCO |
| Filtre de boucle | `src/filtre_boucle.vhd` | Proportionnel + integral, avec anti-emballement |
| VCO numerique | `src/vco_num.vhd` | Accumulateur de phase (NCO), tick de debut de ligne, sortie carree |
| Defauts de synchro | `src/detect_synchro.vhd` | Periode et largeur H, ligne manquante, periode V, trame manquante |
| Detection du burst | `src/detect_burst.vhd` | Detecte la salve de chrominance (amplitude et nombre d'alternances, filtre sur 4 lignes) : image couleur ou N/B |
| Fenetre 3x3 | `src/fenetre_3x3.vhd` | Deux lignes memoire pour voir 3x3 pixels a la fois |
| Contours | `src/detect_contours.vhd` | Flou 1-2-1 puis Sobel abs(Gx) + abs(Gy), seuil reglable en direct |

## Organisation

```
src/          blocs VHDL du projet
tb/           bancs de test (un par bloc + un pour la carte complete)
sim/          scripts ModelSim (compilation, tests, vues des signaux, demo)
fpga/src/     top Nexys 3, generateur VGA 640x480, ROM image, boutons, 7 segments
fpga/ise/     scripts ISE 14.7, projet et bitstream TOP_NEXYS3.bit
fpga/tools/   afficher_image.py : n'importe quelle image vers la carte
fpga/nexys3.ucf  affectation des broches
docs/         demo
```

## Simulation (ModelSim)

Depuis le dossier `sim/` :

```tcl
do run_all.do              ;# tous les bancs de test unitaires (SUCCES / ECHEC)
do run_top.do              ;# la carte complete (TB_TOP_NEXYS3)
do demo.do                 ;# visite guidee des 6 simulations, avec explications
do voir.do TB_PLL_NUM      ;# un banc de test avec ses signaux deja ranges
```

En mode console : `vsim -c -do run_all.do`.

Bancs disponibles pour `voir.do` : `TB_MATRICAGE`, `TB_CONVERSION_NB`,
`TB_DETECT_SYNCHRO`, `TB_DETECT_BURST`, `TB_DETECT_CONTOURS`, `TB_PLL_NUM`.

## Sur la carte (Nexys 3)

La Nexys 3 n'a pas d'entree video : la carte fabrique sa propre image VGA
640x480 a 60 Hz (mire de test ou photo en ROM) et les blocs travaillent dessus.

**Construire et programmer :**

```bash
# construction (ISE 14.7)
bash -c 'source /opt/Xilinx/14.7/ISE_DS/settings64.sh && cd fpga/ise && xtclsh build.tcl'

# programmation (Digilent Adept, cable sur le port USB PROG)
./fpga/programmer.sh

# ou tout en une commande, avec l'image de son choix
python3 fpga/tools/afficher_image.py ~/Images/photo.jpg
```

**Interrupteurs :**

| | Role |
|---|---|
| SW0 | Image en noir et blanc |
| SW1 | Reference de la PLL : synchro interne (0) ou entree externe JA10 (1) |
| SW2 | Burst present dans le signal composite synthetique |
| SW3 | Mire de test (0) ou photo (1) |
| SW4 | Contours |
| SW5 | Avec SW4 : contours en tout ou rien |
| SW6 | Image inversee (negatif) |

**Boutons :** BTNS = reset (seuil a 128), BTNU / BTND = seuil +8 / -8,
BTNR / BTNL = seuil +1 / -1 (maintenus, ils defilent).

**LEDs :** LED0 a LED4 = defauts de synchro (periode H, largeur H, ligne
manquante, periode V, trame manquante), LED5 = synchro correcte,
LED6 = PLL verrouillee, LED7 = couleur detectee (burst).

**7 segments :** le seuil de contour quand SW4 est leve, sinon le compteur
de defauts.

**Pmod JA (oscilloscope) :** JA1 reference de la PLL, JA2 tick, JA3 carre du
VCO, JA4 sortie du XOR, JA7 reference mise en forme, JA10 entree de synchro
externe.

## Ressources (XC6SLX16)

634 slices (27 %), 1993 LUT, 9 DSP, 32/32 BRAM (la photo 256x240 occupe
toute la memoire bloc). Contraintes de temps respectees a 25 MHz.
