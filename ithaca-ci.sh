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
# /brouillons/<nom>/posts/<note>/ ; le journal donne son adresse. Supprimer la
# branche sur puck (git push puck --delete brouillon/<nom>) retire le
# brouillon du site. Le hook ne construit ces branches que si le dépôt de puck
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
EOF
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
        BUILD=${BUILD:-$CACHE/stephane-adjemian.fr-brouillons}
        TARGET=$SITE/brouillons/$NOM
        mkdir -p "$SITE/brouillons"
        brouillons_htaccess > "$SITE/brouillons/.htaccess"
        if [[ $REV =~ ^0+$ ]]; then
            rm -rf "$TARGET"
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
    for dir in $(git diff --name-only master "$REV" -- blog blog-en |
                     cut -d/ -f1,2 | sort -u); do
        [ -d "$dir" ] || continue
        case $dir in
            blog/*) chemin=posts/${dir#blog/} ;;
            blog-en/*) chemin=en/posts/${dir#blog-en/} ;;
        esac
        echo "Note : https://stephane-adjemian.fr/brouillons/$NOM/$chemin/"
    done
fi

echo "Déployé sur $TARGET"
