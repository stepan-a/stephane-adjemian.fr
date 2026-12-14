#!/bin/bash
#
# Écrit les listes des notes, pages/posts/index.org (blog/) et
# pages/en/posts/index.org (blog-en/), lancé par make publish. Ces deux
# fichiers ne sont pas versionnés : une note est listée dès que son
# répertoire contient un index.org, sous le titre de son #+TITLE.
#
# Ordre : la date de la note (#+DATE, mois et année, la même dans les deux
# langues), puis, entre notes du même mois, la date du commit qui a ajouté
# son index.org ; une note pas encore commitée vient en dernier.
#
# Un fichier n'est réécrit que si son contenu change, pour ne pas relancer
# l'export de la page (make publish est incrémental).
set -euo pipefail

cd "$(dirname "$0")"

# Numéro du mois d'une date « Septembre 2026 » ou « September 2026 ».
cle_date() {
    local mois annee n
    read -r mois annee <<<"$1"
    case ${mois,,} in
        janvier|january) n=01 ;;
        février|fevrier|february) n=02 ;;
        mars|march) n=03 ;;
        avril|april) n=04 ;;
        mai|may) n=05 ;;
        juin|june) n=06 ;;
        juillet|july) n=07 ;;
        août|aout|august) n=08 ;;
        septembre|september) n=09 ;;
        octobre|october) n=10 ;;
        novembre|november) n=11 ;;
        décembre|decembre|december) n=12 ;;
        *) n=99 ;;
    esac
    echo "${annee:-9999}$n"
}

mot_cle() {
    sed -n "s/^#+$1:[[:space:]]*//p" "$2" | head -1
}

liste() {
    local source=$1 f date ajout titre
    for f in "$source"/*/index.org; do
        [ -f "$f" ] || continue
        date=$(cle_date "$(mot_cle DATE "$f")")
        ajout=$(git log --diff-filter=A --format=%at -- "$f" 2>/dev/null | tail -1)
        titre=$(mot_cle TITLE "$f")
        printf '%s\t%s\t%s\t%s\n' "$date" "${ajout:-9999999999}" \
               "$(basename "$(dirname "$f")")" "$titre"
    done | sort -t$'\t' -k1,1n -k2,2n |
        awk -F'\t' '{ printf "- [[./%s][%s]]\n\n", $3, $4 }'
}

ecrit() {
    local fichier=$1 tmp
    tmp=$(mktemp)
    cat > "$tmp"
    if cmp -s "$tmp" "$fichier"; then
        rm -f "$tmp"
    else
        mv "$tmp" "$fichier"
        chmod 644 "$fichier"
    fi
}

entete() {
    local lang=$1 css=$2
    cat <<EOF
#+TITLE: Notes
#+AUTHOR:    Stéphane Adjemian
#+EMAIL:     stepan@adjemian.eu
#+LANGUAGE:  $lang
#+OPTIONS:   H:3 num:nil toc:nil \\n:nil @:t ::t |:t ^:nil -:t f:t *:t TeX:t LaTeX:nil skip:t d:t tags:not-in-toc creator:t timestamp:t author:t
#+HTML_HEAD: <link rel="stylesheet" type="text/css" href="$css">
#+HTML_HEAD: <link rel="canonical" href="https://stephane-adjemian.fr/$([ "$lang" = fr ] || echo en/)posts/" />
#+HTML_HEAD: <link rel="alternate" hreflang="fr" href="https://stephane-adjemian.fr/posts/" />
#+HTML_HEAD: <link rel="alternate" hreflang="en" href="https://stephane-adjemian.fr/en/posts/" />
#+HTML_HEAD: <link rel="alternate" hreflang="x-default" href="https://stephane-adjemian.fr/en/posts/" />

# Fichier écrit par notes-index.sh (make publish) : ne pas le modifier.

EOF
}

mkdir -p pages/posts pages/en/posts
{ entete fr ../css/stylesheet.css; liste blog; } | ecrit pages/posts/index.org
{ entete en-GB ../../css/stylesheet.css; liste blog-en; } | ecrit pages/en/posts/index.org
