#!/usr/bin/env python3
"""Met à jour la coloration syntaxique de Dynare d'après le préprocesseur.

    tools/dynare-grammar.py [--check] [PRÉPROCESSEUR]

PRÉPROCESSEUR est une copie locale du dépôt du préprocesseur ; à défaut, la
variable d'environnement DYNARE_PREPROCESSOR, ou
~/works/Dynare/dynare/preprocessor. Le script lit src/DynareFlex.ll et
src/DynareBison.yy et réécrit les listes de mots placées entre les deux
marqueurs de assets/highlight/languages/dynare.js :

- BLOCS et COMMANDES : mots reconnus en début d'instruction (état INITIAL) ;
- FONCTIONS : mots suivis d'une parenthèse dans les règles des expressions ;
- LOIS : mots en _pdf.

Le reste de la grammaire s'écrit à la main. En particulier, rien ne distingue
dans le préprocesseur les mots-clés propres aux blocs (stderr, periods...) des
options : le script signale ceux qu'il ne connaît pas, à ajouter à DANS_BLOCS
(dans dynare.js) ou à IGNORES (ci-dessous).

Avec --check, rien n'est écrit, et le code de retour est 1 si les listes ne
sont pas à jour.
"""

import argparse
import os
import re
import sys
from pathlib import Path

JS = Path(__file__).resolve().parent.parent / "assets/highlight/languages/dynare.js"
DEBUT = "  // --- Listes engendrées par tools/dynare-grammar.py ---\n"
FIN = "  // --- Fin des listes engendrées ---\n"

# Le motif de « verbatim; » n'est pas un simple mot dans DynareFlex.ll.
BLOCS_EN_PLUS = {"verbatim"}

# Mots propres aux blocs que l'on ne colore pas : ce sont des options
# (« learnt_in(2) » a l'allure d'une fonction).
IGNORES = set("""
    all_values_required auxname_target_nonstationary bind coeff component
    diagonal_only equation error_bind error_relax exclusion
    from_initval_to_endval lag learnt_in observation_trend_base_period
    overwrite relative_to_initval relax restriction solve_from_equation
    stderr_multiples surprise target use_calibration
""".split())


def extrait(racine):
    """Listes de mots, et mots reconnus seulement à l'intérieur d'un bloc."""
    lex = (racine / "src/DynareFlex.ll").read_text(encoding="utf-8")
    yacc = (racine / "src/DynareBison.yy").read_text(encoding="utf-8")
    listes = {"BLOCS": set(BLOCS_EN_PLUS), "COMMANDES": set(), "FONCTIONS": set(), "LOIS": set()}
    jetons, dans_blocs = {}, set()
    # <ÉTATS>mot { action }
    for etats, mot, action in re.findall(r"^<([A-Z_,]+)>([A-Za-z]\w*)\s*\{(.*?)\}", lex, re.M | re.S):
        jeton = re.search(r"token::(\w+)", action)
        if jeton:
            jetons.setdefault(jeton[1], set()).add(mot)
        if mot.endswith("_pdf"):
            listes["LOIS"].add(mot)
        elif etats == "INITIAL" and re.search(r"BEGIN\W+DYNARE_BLOCK", action):
            listes["BLOCS"].add(mot)
        elif etats == "INITIAL" and re.search(r"BEGIN\W+DYNARE_STATEMENT", action):
            listes["COMMANDES"].add(mot)
        elif etats == "DYNARE_BLOCK":
            dans_blocs.add(mot)
    # Les règles expression, model_expression, etc. : « | EXP '(' expression ')' ».
    for regle in re.findall(r"^\w*expression\s*:(.*?)^\s*;\s*$", yacc, re.M | re.S):
        for jeton in re.findall(r"(?:^|\|)\s*([A-Z_0-9]+) '\('", regle, re.M):
            listes["FONCTIONS"] |= jetons.get(jeton, set()) - IGNORES
    return listes, dans_blocs - set().union(*listes.values())


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--check", action="store_true", help="ne rien écrire")
    p.add_argument("preprocesseur", nargs="?", type=Path, default=Path(
        os.environ.get("DYNARE_PREPROCESSOR", "~/works/Dynare/dynare/preprocessor")))
    args = p.parse_args()

    try:
        listes, dans_blocs = extrait(args.preprocesseur.expanduser())
    except OSError as erreur:
        sys.exit(f"Préprocesseur introuvable : {erreur}")

    js = JS.read_text(encoding="utf-8")
    if js.count(DEBUT) != 1 or js.count(FIN) != 1:
        sys.exit(f"Marqueurs absents de {JS}")
    avant, reste = js.split(DEBUT)
    ancien, apres = reste.split(FIN)
    actuelles = {n: set(m.split()) for n, m in re.findall(r"const (\w+) = '([^']*)'", ancien)}

    # Une liste qui fond trahit un changement de forme du préprocesseur, que
    # les expressions régulières ci-dessus ne savent plus lire.
    for nom, mots in listes.items():
        if len(mots) < max(1, len(actuelles.get(nom, ())) / 2):
            sys.exit(f"{nom} : {len(mots)} mots trouvés seulement ; rien n'est modifié. "
                     "La forme des fichiers du préprocesseur a sans doute changé.")

    for nom, mots in listes.items():
        for signe, ecart in (("+", mots - actuelles.get(nom, set())),
                             ("-", actuelles.get(nom, set()) - mots)):
            if ecart:
                print(f"{nom} {signe} {' '.join(sorted(ecart))}")

    a_la_main = set(re.search(r"const DANS_BLOCS = '([^']*)'", js)[1].split())
    inconnus = dans_blocs - a_la_main - IGNORES
    if inconnus:
        print("À classer (DANS_BLOCS dans dynare.js, ou IGNORES dans ce script) :",
              " ".join(sorted(inconnus)))
    disparus = a_la_main - dans_blocs
    if disparus:
        print("Dans DANS_BLOCS mais absents du préprocesseur :", " ".join(sorted(disparus)))

    nouveau = "".join(f"  const {n} = '{' '.join(sorted(m))}';\n" for n, m in listes.items())
    if nouveau == ancien:
        print("Les listes sont à jour.")
    elif args.check:
        sys.exit("Les listes ne sont pas à jour.")
    else:
        JS.write_text(avant + DEBUT + nouveau + FIN + apres, encoding="utf-8")
        print(f"{JS.name} est mis à jour.")


if __name__ == "__main__":
    main()
