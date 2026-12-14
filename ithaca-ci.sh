#!/bin/bash
#
# Construction et mise en ligne du site, lancées sur puck par le hook
# post-receive à chaque push sur master.
#
# Le site n'est pas construit dans l'arbre de travail du dépôt de puck :
# org-babel.sh réenregistre les index.org des notes, et un arbre de travail
# modifié fait refuser les push suivants (receive.denyCurrentBranch est à
# updateInstead). Il l'est dans un worktree séparé, conservé d'un push à
# l'autre avec output/ et .build/ : la construction est incrémentale (voir le
# Makefile). Ce worktree partage les objets git et le stockage LFS du dépôt,
# rien n'est téléchargé hormis le sous-module.
#
# Variables : FORCE=1 refait tout, BUILD et TARGET changent le répertoire de
# construction et celui du site. Pour relancer la construction sans push :
# /puck/git/trigger-ci.sh stephane-adjemian.fr
set -euo pipefail

# Le hook hérite de GIT_DIR=. (relatif à .git/) puis se place dans l'arbre de
# travail : ce GIT_DIR ne désigne alors plus le dépôt.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

REPO=$(git rev-parse --show-toplevel)
REV=$(git -C "$REPO" rev-parse HEAD)
BUILD=${BUILD:-$HOME/.cache/puck-ci/stephane-adjemian.fr}
TARGET=${TARGET:-/puck/www/stephane-adjemian.fr}
export TERM=${TERM:-linux}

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

echo "Construction de $(git log --oneline -1)"
make publish
make assets
make clean

# Pas de --delete : d'autres contenus sont déployés dans $TARGET (vitae/).
rsync --recursive --links --times --exclude=/.gitignore output/ "$TARGET/"

echo "Déployé sur $TARGET"
