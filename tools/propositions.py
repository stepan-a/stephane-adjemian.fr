#!/usr/bin/env python3
"""Met à jour les numéros des propositions dans les renvois d'une note.

    tools/propositions.py [--check] FICHIER.org...

Les propositions sont numérotées par la feuille de style, dans l'ordre du
texte : Org ne connaît pas ces numéros, qu'il faut écrire dans les liens,
[[prop-nom][proposition 3]] ou [[prop-nom][3]], où prop-nom est le #+NAME du
bloc. Ce script les recalcule, après un ajout ou un déplacement.

Avec --check, rien n'est écrit, et le code de retour est 1 si des numéros ne
sont pas à jour.
"""

import argparse
import re
import sys
from pathlib import Path

BLOC = re.compile(r"(?:^#\+NAME: *(\S+)\n)?^#\+BEGIN_proposition\b", re.M | re.I)
RENVOI = re.compile(r"\[\[(prop-[\w-]+)\]\[(proposition )?\d+\]\]")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="ne rien écrire")
    parser.add_argument("fichiers", nargs="+", type=Path)
    args = parser.parse_args()
    retard = False
    for fichier in args.fichiers:
        texte = fichier.read_text(encoding="utf-8")
        numeros = {m[1]: i for i, m in enumerate(BLOC.finditer(texte), 1) if m[1]}
        inconnus = {m[1] for m in RENVOI.finditer(texte)} - set(numeros)
        if inconnus:
            sys.exit(f"{fichier} : propositions inconnues : {', '.join(sorted(inconnus))}")
        nouveau = RENVOI.sub(
            lambda m: f"[[{m[1]}][{m[2] or ''}{numeros[m[1]]}]]", texte)
        if nouveau == texte:
            continue
        retard = True
        print(f"{fichier} : numéros {'à mettre' if args.check else 'mis'} à jour")
        if not args.check:
            fichier.write_text(nouveau, encoding="utf-8")
    return 1 if args.check and retard else 0


if __name__ == "__main__":
    sys.exit(main())
