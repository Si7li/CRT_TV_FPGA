#!/usr/bin/env python3
"""Affiche n'importe quelle image sur l'ecran VGA de la Nexys 3.

Enchaine les 3 etapes :
  1. conversion : l'image (jpg, png, ... toute taille) est mise a 256x240,
     ses couleurs reduites aux 256 couleurs du port VGA (3 bits R, 3 bits V,
     2 bits B) avec tramage, et ecrite dans fpga/src/image_rom.txt
     (+ un apercu de l'ecran dans fpga/src/image_apercu.png) ;
  2. construction : ISE refait le fichier de programmation
     fpga/ise/TOP_NEXYS3.bit avec la nouvelle image (2 a 4 minutes) ;
  3. programmation de la carte (Digilent Adept).

Sur la carte : SW3 en haut = photo (SW0 la passe en noir et blanc).

Usage :
    python3 afficher_image.py <image> [options]

Options :
    --remplir      remplit tout le cadre 256x240 en recadrant l'image
                   (par defaut l'image entiere est gardee, avec des bandes
                   noires si sa forme n'est pas celle du cadre)
    --sans-tramage couleurs les plus proches, sans tramage
    --apercu-seul  conversion + apercu uniquement (ni ISE ni carte)
    --sans-flash   conversion + construction, sans programmer la carte
"""
import argparse
import os
import re
import shutil
import signal
import subprocess
import sys
import time

from PIL import Image, ImageOps

LARG, HAUT = 256, 240               # taille de l'image en memoire
TAILLE_ROM = 65536                  # 32 blocs RAM de 2 Ko

ICI = os.path.dirname(os.path.abspath(__file__))
FPGA = os.path.dirname(ICI)
ROM_TXT = os.path.join(FPGA, "src", "image_rom.txt")
APERCU = os.path.join(FPGA, "src", "image_apercu.png")
ISE_DIR = os.path.join(FPGA, "ise")
BIT = os.path.join(ISE_DIR, "TOP_NEXYS3.bit")
ISE_SETTINGS = os.environ.get("XILINX_SETTINGS",
                              "/opt/Xilinx/14.7/ISE_DS/settings64.sh")

# etapes ISE affichees pendant la construction
ETAPES = {
    "Synthesize - XST": "synthese (VHDL -> portes logiques, image chargee en RAM)",
    "Translate": "traduction (lecture des broches nexys3.ucf)",
    "Map": "placement des blocs dans le FPGA",
    "Place & Route": "placement et routage",
    "Generate Post-Place & Route Static Timing": "verification du timing",
    "Generate Programming File": "creation du fichier .bit",
}


# ---------------------------------------------------------------- conversion
def palette_332():
    """Les 256 couleurs 3-3-2, etalees sur 0..255 comme sur l'ecran."""
    pal = []
    for i in range(256):
        r, v, b = (i >> 5) & 7, (i >> 2) & 7, i & 3
        pal += [r * 255 // 7, v * 255 // 7, b * 255 // 3]
    img = Image.new("P", (1, 1))
    img.putpalette(pal)
    return img


def charger(chemin):
    img = Image.open(chemin)
    img = ImageOps.exif_transpose(img)          # photos de telephone tournees
    if img.mode in ("RGBA", "LA", "P"):
        img = img.convert("RGBA")
        fond = Image.new("RGBA", img.size, (0, 0, 0, 255))
        img = Image.alpha_composite(fond, img)  # transparence -> noir
    return img.convert("RGB")


def cadrer(img, remplir):
    """Met l'image dans le cadre 256x240, entiere ou recadree."""
    if remplir:
        return ImageOps.fit(img, (LARG, HAUT), Image.LANCZOS)
    copie = img.copy()
    copie.thumbnail((LARG, HAUT), Image.LANCZOS)
    if copie.width < LARG and copie.height < HAUT:   # petite image : agrandir
        e = min(LARG / copie.width, HAUT / copie.height)
        copie = img.resize((max(1, round(img.width * e)),
                            max(1, round(img.height * e))), Image.LANCZOS)
    cadre = Image.new("RGB", (LARG, HAUT))
    cadre.paste(copie, ((LARG - copie.width) // 2, (HAUT - copie.height) // 2))
    return cadre


def convertir(chemin, remplir, tramage):
    img = cadrer(charger(chemin), remplir)
    dither = Image.Dither.FLOYDSTEINBERG if tramage else Image.Dither.NONE
    q = img.quantize(palette=palette_332(), dither=dither)
    if hasattr(q, "get_flattened_data"):
        codes = list(q.get_flattened_data())     # indice = code RRRVVVBB
    else:
        codes = list(q.getdata())

    with open(ROM_TXT, "w") as f:
        for c in codes:
            f.write(f"{c:08b}\n")
        f.write("00000000\n" * (TAILLE_ROM - len(codes)))

    # apercu : l'ecran 640x480 tel que la carte l'affiche
    ecran = Image.new("RGB", (640, 480))
    ecran.paste(q.convert("RGB").resize((2 * LARG, 2 * HAUT), Image.NEAREST),
                ((640 - 2 * LARG) // 2, 0))
    ecran.save(APERCU)
    print(f"[1/3] Image convertie : {ROM_TXT}")
    print(f"      Apercu de l'ecran : {APERCU}")


# -------------------------------------------------------------- construction
def construire():
    if not os.path.isfile(ISE_SETTINGS):
        sys.exit(f"ISE introuvable ({ISE_SETTINGS}). "
                 "Indiquer le bon chemin dans la variable XILINX_SETTINGS.")
    if not os.path.isfile(os.path.join(ISE_DIR, "TV_VGA_nexys3.xise")):
        sys.exit("Projet ISE absent : lancer d'abord create_project.tcl (voir fpga/ise).")
    print("[2/3] Construction ISE (1 a 4 minutes, ne pas interrompre) :")
    avant = os.path.getmtime(BIT) if os.path.exists(BIT) else 0
    log = os.path.join(ISE_DIR, "build_log.txt")
    debut = time.time()
    with open(log, "w") as f:
        proc = subprocess.Popen(
            ["bash", "-c", f'source "{ISE_SETTINGS}" >/dev/null 2>&1 && xtclsh build.tcl'],
            cwd=ISE_DIR, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, errors="replace", start_new_session=True)
        try:
            for ligne in proc.stdout:
                f.write(ligne)
                m = re.match(r'Started : "(.+)"\.', ligne)
                if m:
                    etape = ETAPES.get(m.group(1), m.group(1))
                    print(f"      {int(time.time() - debut):4d} s  {etape}", flush=True)
            proc.wait()
        except KeyboardInterrupt:
            os.killpg(proc.pid, signal.SIGTERM)     # arrete aussi les outils ISE
            proc.wait()
            sys.exit("\nConstruction interrompue. L'ancien fichier .bit n'a pas ete "
                     "remplace : relancer le script pour la nouvelle image.")
    print(f"      {int(time.time() - debut):4d} s  termine")
    texte = open(log, errors="replace").read()
    if (proc.returncode != 0 or "completed successfully" not in texte
            or not os.path.exists(BIT) or os.path.getmtime(BIT) <= avant):
        erreurs = [l for l in texte.splitlines() if l.startswith("ERROR")]
        print("\n".join(erreurs[:15]) or texte[-2000:])
        sys.exit(f"La construction a echoue, details dans {log}")

    twr = os.path.join(ISE_DIR, "TOP_NEXYS3.twr")
    if os.path.exists(twr) and "All constraints were met" not in open(twr, errors="replace").read():
        print("      ATTENTION : contraintes de timing non respectees (voir TOP_NEXYS3.twr)")
    mrp = os.path.join(ISE_DIR, "TOP_NEXYS3_map.mrp")
    if os.path.exists(mrp):
        m = re.search(r"Number of RAMB16BWERs:\s+(\d+) out of\s+(\d+)", open(mrp, errors="replace").read())
        if m:
            print(f"      Blocs RAM utilises : {m.group(1)} / {m.group(2)}")
    print(f"      Fichier de programmation : {BIT}")


# -------------------------------------------------------------- programmation
def programmer():
    if not shutil.which("djtgcfg"):
        sys.exit("djtgcfg introuvable : installer Digilent Adept.")
    enum = subprocess.run(["djtgcfg", "enum"], capture_output=True, text=True).stdout
    m = re.search(r"^Device:\s*(\S+)", enum, re.M)
    if not m:
        sys.exit("Aucune carte trouvee : verifier le cable USB (port PROG) et l'interrupteur POWER.")
    print(f"[3/3] Programmation de la carte {m.group(1)}...")
    r = subprocess.run(["djtgcfg", "prog", "-d", m.group(1), "-i", "0", "-f", BIT],
                       capture_output=True, text=True)
    if "Programming succeeded" not in r.stdout:
        print(r.stdout + r.stderr)
        sys.exit("La programmation a echoue.")
    print("      Programmation reussie : mettre SW3 en haut pour voir l'image.")


def main():
    p = argparse.ArgumentParser(
        description="Affiche une image sur l'ecran VGA de la Nexys 3.")
    p.add_argument("image")
    p.add_argument("--remplir", action="store_true",
                   help="remplir le cadre en recadrant (sinon bandes noires)")
    p.add_argument("--sans-tramage", action="store_true",
                   help="sans tramage des couleurs")
    p.add_argument("--apercu-seul", action="store_true",
                   help="seulement la conversion et l'apercu")
    p.add_argument("--sans-flash", action="store_true",
                   help="ne pas programmer la carte")
    a = p.parse_args()

    if not os.path.isfile(a.image):
        sys.exit(f"Image introuvable : {a.image}")
    convertir(a.image, a.remplir, not a.sans_tramage)
    if a.apercu_seul:
        return
    construire()
    if not a.sans_flash:
        programmer()


if __name__ == "__main__":
    main()
