#!/bin/bash
#
# Commence une note en brouillon privé :
#
#   ./nouveau-brouillon.sh [-n] <nom> <répertoire-fr> [<répertoire-en>]
#
# Crée la branche brouillon/<nom> à partir de master, y écrit le squelette de
# la note (blog/<répertoire-fr>/index.org) et, si un répertoire anglais est
# donné, celui de sa traduction (blog-en/<répertoire-en>/index.org, avec
# #+ORIGINAL), commite, puis pousse la branche sur puck en la faisant suivre
# puck : un simple « git push » l'y renvoie ensuite, jamais sur GitHub.
# puck met le brouillon en ligne, derrière un mot de passe, sous
# https://stephane-adjemian.fr/brouillons/<nom>/ (voir ithaca-ci.sh).
#
# -n : ne pas pousser sur puck.
#
# Pour publier le brouillon : ./publie-brouillon.sh <nom>
set -euo pipefail

cd "$(dirname "$0")"

usage() {
    sed -n 's/^#   //p' "$0" >&2
    exit 2
}

POUSSE=1
while getopts n opt; do
    case $opt in
        n) POUSSE=0 ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))
[ $# -eq 2 ] || [ $# -eq 3 ] || usage

NOM=$1 FR=$2 EN=${3:-}
BRANCHE=brouillon/$NOM

erreur() { echo "nouveau-brouillon : $*" >&2; exit 1; }

for n in "$NOM" "$FR" ${EN:+"$EN"}; do
    [[ $n =~ ^[a-z0-9][a-z0-9-]*$ ]] || erreur "« $n » : minuscules, chiffres et tirets seulement"
done
# posts/ et en/ portent les listes des brouillons sur le site.
[ "$NOM" != posts ] && [ "$NOM" != en ] || erreur "le nom « $NOM » est réservé"

git diff --quiet && git diff --cached --quiet || erreur "l'arbre de travail a des modifications non commitées"
git show-ref --quiet "refs/heads/$BRANCHE" && erreur "la branche $BRANCHE existe déjà"
[ -z "$(git ls-remote --heads puck "$BRANCHE")" ] || erreur "la branche $BRANCHE existe déjà sur puck"
for d in "blog/$FR" ${EN:+"blog-en/$EN"}; do
    git cat-file -e "master:$d/index.org" 2>/dev/null && erreur "la note $d existe déjà sur master"
done

# Un brouillon commencé sur un master en retard aurait à rattraper master.
git fetch --quiet puck master
[ "$(git rev-parse master)" = "$(git rev-parse puck/master)" ] ||
    echo "Attention : master local et puck/master diffèrent." >&2

MOIS_FR=(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)
MOIS_EN=(January February March April May June July August September October November December)
m=$(( 10#$(date +%m) - 1 ))
DATE_FR="${MOIS_FR[$m]^} $(date +%Y)"
DATE_EN="${MOIS_EN[$m]} $(date +%Y)"

# En-tête et premier bloc des notes : ceux des notes publiées. Le bloc bash
# crée l'environnement Python de la note ; les blocs python s'exécutent dans
# la session $NOM (FR) ou $NOM-en (EN), voir org-babel.sh et le Makefile.
squelette() {
    local lang=$1 haut=$2 css=$3 titre=$4 original=$5 date=$6 session=$7 resume=$8
    cat <<EOF
#+OPTIONS:   H:3 num:nil toc:nil \\n:nil @:t ::t |:t ^:nil -:t f:t *:t TeX:t LaTeX:t skip:t d:t tags:not-in-toc creator:t timestamp:nil author:nil title:nil html5-fancy:t
#+HTML_DOCTYPE: html5
#+HTML_HEAD: <link rel="stylesheet" type="text/css" href="$haut/css/stylesheet-blog.css">
#+HTML_HEAD: <link rel="stylesheet" type="text/css" href="$haut/css/$css">
#+HTML_HEAD: <link rel="stylesheet" type="text/css" href="$haut/fontawesome/css/all.css" />
#+HTML_HEAD: <link rel="stylesheet" href="$haut/highlight/styles/base16/solarized-light.min.css">
#+HTML_HEAD: <script src="$haut/highlight/highlight.min.js"></script>
#+HTML_HEAD: <script>hljs.highlightAll();</script>
#+LANGUAGE: $lang
#+STARTUP: latexpreview
#+TITLE: $titre
${original:+#+ORIGINAL: $original
}#+DATE: $date
#+AUTHOR: Stéphane Adjemian
#+EMAIL: stephane.adjemian@univ-lemans.fr
#+PROPERTY: header-args:python :python /tmp/blog-$NOM/bin/python

#+BEGIN_QUOTE
$resume
#+END_QUOTE

#+BEGIN_SRC bash :results silent :exports none :async t
  python3 -m venv /tmp/blog-$NOM
  source /tmp/blog-$NOM/bin/activate
  pip install numpy matplotlib pandas
#+END_SRC

#+begin_src python :session $session :exports none :results none
  import numpy as np
  import matplotlib.pyplot as plt
#+end_src
EOF
}

git switch --quiet -c "$BRANCHE" master
mkdir -p "blog/$FR"
squelette fr ../.. theorems-fr.css "Titre à définir" "" "$DATE_FR" "$NOM" \
          "Résumé à écrire." > "blog/$FR/index.org"
git add "blog/$FR/index.org"
if [ -n "$EN" ]; then
    mkdir -p "blog-en/$EN"
    squelette en-GB ../../.. theorems-en.css "Title to be written" "$FR" "$DATE_EN" "$NOM-en" \
              "Abstract to be written." > "blog-en/$EN/index.org"
    git add "blog-en/$EN/index.org"
fi
git commit --quiet -m "Commence le brouillon $NOM"
echo "Branche $BRANCHE créée : blog/$FR/index.org${EN:+ et blog-en/$EN/index.org}"

if [ "$POUSSE" = 1 ]; then
    git push --set-upstream puck "$BRANCHE"
    echo "Brouillon en ligne : https://stephane-adjemian.fr/brouillons/$NOM/posts/$FR/"
else
    echo "Pour le mettre en ligne : git push --set-upstream puck $BRANCHE"
fi
