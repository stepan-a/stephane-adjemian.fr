#!/bin/bash
#
# Construction et mise en ligne du site, lancées sur puck par le hook
# post-receive à chaque push sur master, et à chaque push d'une branche
# brouillon/<nom> (voir « Brouillons » plus bas).
#
# Le site n'est pas construit dans l'arbre de travail du dépôt de puck :
# org-babel.sh réenregistre les index.org des notes, et un arbre de travail
# modifié fait refuser les push suivants (receive.denyCurrentBranch est à
# updateInstead). Il l'est dans un worktree séparé, conservé d'un push à
# l'autre avec output/ et .build/ : la construction est incrémentale (voir le
# Makefile). Ce worktree partage les objets git et le stockage LFS du dépôt,
# rien n'est téléchargé hormis le sous-module.
#
# Brouillons : une branche brouillon/<nom> poussée sur puck (et seulement sur
# puck, pour que la note reste privée) est construite dans un second worktree
# et mise en ligne sous /brouillons/<nom>/, protégé par un mot de passe et
# exclu des moteurs de recherche (voir brouillons_htaccess). La note se lit à
# /brouillons/<nom>/posts/<note>/ ; le journal donne son adresse, et les
# pages /brouillons/posts/ et /brouillons/en/posts/ (où mène /brouillons/)
# listent les notes de tous les brouillons en ligne. Supprimer la branche sur
# puck (git push puck --delete brouillon/<nom>) retire le brouillon du site. Le hook ne construit ces branches que si le dépôt de puck
# a ci.branches à brouillon/*.
#
# Variables : FORCE=1 refait tout, BUILD et TARGET changent le répertoire de
# construction et celui du site. CI_BRANCH et CI_REV, donnés par le hook,
# désignent la branche et le commit poussés (master et HEAD par défaut). Pour
# relancer la construction de master sans push :
# /puck/git/trigger-ci.sh stephane-adjemian.fr
set -euo pipefail

# Le hook hérite de GIT_DIR=. (relatif à .git/) puis se place dans l'arbre de
# travail : ce GIT_DIR ne désigne alors plus le dépôt.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

REPO=$(git rev-parse --show-toplevel)
BRANCH=${CI_BRANCH:-master}
REV=${CI_REV:-$(git -C "$REPO" rev-parse HEAD)}
SITE=${TARGET:-/puck/www/stephane-adjemian.fr}
CACHE=$HOME/.cache/puck-ci
export TERM=${TERM:-linux}

# Fichier des mots de passe des brouillons, hors du site. Pour changer le mot
# de passe : htpasswd -B /puck/www/.htpasswd-stephane-adjemian.fr brouillon
HTPASSWD=/puck/www/.htpasswd-stephane-adjemian.fr

brouillons_htaccess() {
    cat <<EOF
# Écrit par ithaca-ci.sh : brouillons privés.
AuthType Basic
AuthName "Brouillons"
AuthUserFile $HTPASSWD
Require valid-user
Header always set X-Robots-Tag "noindex, nofollow"
Options -Indexes
RedirectMatch 302 ^/brouillons/?$ /brouillons/posts/
EOF
}

# Listes des notes de tous les brouillons en ligne, une par langue
# (/brouillons/posts/ et /brouillons/en/posts/), refaites à chaque mise en
# ligne ou suppression d'un brouillon. Chaque brouillon décrit ses notes dans
# son fichier .notes : langue, chemin, titre et date, séparés par des
# tabulations (titre et date tirés du HTML produit par l'export).
brouillons_listes() {
    local lang dir ici notes titre autre autre_lang autre_label vide fichier tmp nom lignes
    for lang in fr en; do
        if [ "$lang" = fr ]; then
            dir=$SITE/brouillons/posts ici=/brouillons/posts/ notes=/posts/ titre=Brouillons
            autre=/brouillons/en/posts/ autre_lang=en autre_label=English
            vide="Aucun brouillon en ligne."
        else
            dir=$SITE/brouillons/en/posts ici=/brouillons/en/posts/ notes=/en/posts/ titre=Drafts
            autre=/brouillons/posts/ autre_lang=fr autre_label=Français
            vide="No draft online."
        fi
        lignes=""
        for fichier in "$SITE"/brouillons/*/.notes; do
            [ -f "$fichier" ] || continue
            nom=$(basename "$(dirname "$fichier")")
            lignes+=$(awk -F'\t' -v lang="$lang" -v nom="$nom" '$1 == lang {
                printf "<li><a href=\"/brouillons/%s/%s/\">%s</a> <span class=\"brouillon-meta\">· %s · %s</span></li>\n", nom, $2, $3, $4, nom }' "$fichier")$'\n'
        done
        mkdir -p "$dir"
        tmp=$(mktemp "$dir/.index.XXXXXX")
        {
            cat <<EOF
<!DOCTYPE html>
<html lang="$lang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>$titre</title>
<link rel="stylesheet" type="text/css" href="/css/stylesheet.css?v=2">
<script id="MathJax-script" async src="/mathjax/tex-mml-chtml.js"></script>
</head>
<body>
<header class="site-header">
<div class="site-header-inner">
<a class="site-name" href="/">Stéphane Adjemian</a>
<nav>
<a href="$notes">Notes</a>
<a href="$ici" aria-current="page">$titre</a>
<a class="site-lang" href="$autre" lang="$autre_lang" hreflang="$autre_lang">$autre_label</a>
</nav>
</div>
</header>
<div id="content" class="content">
<h1 class="title">$titre</h1>
EOF
            if [ -n "${lignes//$'\n'/}" ]; then
                printf '<ul class="org-ul">\n%s</ul>\n' "$lignes"
            else
                printf '<p>%s</p>\n' "$vide"
            fi
            printf '</div>\n</body>\n</html>\n'
        } > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$dir/index.html"
    done
}

case $BRANCH in
    master)
        BUILD=${BUILD:-$CACHE/stephane-adjemian.fr}
        TARGET=$SITE
        ;;
    brouillon/*)
        NOM=${BRANCH#brouillon/}
        if [[ ! $NOM =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
            echo "Nom de brouillon invalide : $NOM (minuscules, chiffres et tirets)" >&2
            exit 1
        fi
        # posts/ et en/ portent les listes des brouillons.
        if [ "$NOM" = posts ] || [ "$NOM" = en ]; then
            echo "Nom de brouillon réservé : $NOM" >&2
            exit 1
        fi
        BUILD=${BUILD:-$CACHE/stephane-adjemian.fr-brouillons}
        TARGET=$SITE/brouillons/$NOM
        mkdir -p "$SITE/brouillons"
        brouillons_htaccess > "$SITE/brouillons/.htaccess"
        if [[ $REV =~ ^0+$ ]]; then
            rm -rf "$TARGET"
            brouillons_listes
            echo "Brouillon $NOM retiré du site"
            exit 0
        fi
        ;;
    *)
        echo "Branche non prise en charge : $BRANCH" >&2
        exit 1
        ;;
esac

mkdir -p "$(dirname "$BUILD")"

# Deux push rapprochés : le second attend la fin du premier.
exec 9>"$BUILD.lock"
flock 9

if [ ! -e "$BUILD/.git" ]; then
    git -C "$REPO" worktree prune
    git -C "$REPO" worktree add --detach "$BUILD" "$REV"
fi

cd "$BUILD"
# Pas de git clean : output/ et .build/ portent l'état de la construction.
git checkout --quiet --detach --force "$REV"
git submodule update --init --recursive
git lfs checkout

if [ "$BRANCH" != master ]; then
    # Les notes identiques à celles de master ont déjà leurs résultats dans
    # leur index.org : on les marque comme exécutées, pour que babel ne tourne
    # que sur les notes nouvelles ou modifiées par le brouillon (le checkout
    # rend les fichiers plus récents que les marques).
    for dir in blog/*/ blog-en/*/; do
        dir=${dir%/}
        [ -f "$dir/index.org" ] || continue
        if git cat-file -e "master:$dir/index.org" 2>/dev/null &&
           git diff --quiet master "$REV" -- "$dir"; then
            mkdir -p ".build/babel/$(dirname "$dir")"
            touch ".build/babel/$dir.stamp"
        fi
    done
fi

echo "Construction de $BRANCH : $(git log --oneline -1)"
make publish
make assets
make clean

if [ "$BRANCH" = master ]; then
    # Pas de --delete : d'autres contenus sont déployés dans $TARGET (vitae/,
    # brouillons/).
    rsync --recursive --links --times --exclude=/.gitignore output/ "$TARGET/"
else
    # Le brouillon est une copie du site sans les gros fichiers (articles,
    # transparents, tout le sous-module Font Awesome) ni ce que les pages
    # chargent par une adresse absolue (MathJax, scripts). Sans les .htaccess
    # de redirection de langue, qui renverraient vers les notes publiées.
    rsync --recursive --links --times --delete --delete-excluded \
          --exclude=/.gitignore --exclude=.htaccess \
          --include=/fontawesome/css/ --include=/fontawesome/webfonts/ \
          --exclude=/fontawesome/* \
          --exclude=/papers --exclude=/thesis --exclude=/oldies \
          --exclude=/dynare --exclude=/mathjax --exclude=/js \
          output/ "$TARGET/"
    # Les liens absolus vers les notes (menu « Notes », lien vers l'autre
    # langue) restent dans le brouillon : sur le site publié, la note du
    # brouillon n'existe pas encore.
    find "$TARGET" -name '*.html' -exec sed -i \
         -e "s|href=\"/posts/|href=\"/brouillons/$NOM/posts/|g" \
         -e "s|href=\"/en/posts/|href=\"/brouillons/$NOM/en/posts/|g" {} +
    : > "$TARGET/.notes"
    for dir in $(git diff --name-only master "$REV" -- blog blog-en |
                     cut -d/ -f1,2 | sort -u); do
        [ -f "$dir/index.org" ] || continue
        case $dir in
            blog/*) lang=fr chemin=posts/${dir#blog/} ;;
            blog-en/*) lang=en chemin=en/posts/${dir#blog-en/} ;;
        esac
        page=output/$chemin/index.html
        [ -f "$page" ] || continue
        titre=$(sed -n 's:.*<h1 class="title">\(.*\)</h1>.*:\1:p' "$page" | head -1)
        date=$(sed -n 's:.*<p class="note-meta">\([^<]*\) · .*:\1:p' "$page" | head -1)
        printf '%s\t%s\t%s\t%s\n' "$lang" "$chemin" "$titre" "$date" >> "$TARGET/.notes"
        echo "Note : https://stephane-adjemian.fr/brouillons/$NOM/$chemin/"
    done
    brouillons_listes
fi

echo "Déployé sur $TARGET"
