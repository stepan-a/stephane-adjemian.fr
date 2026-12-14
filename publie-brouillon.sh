#!/bin/bash
#
# Publie un brouillon :
#
#   ./publie-brouillon.sh [-y] [-m <message>] <nom>
#
# Vérifie que master est à jour avec puck, montre les notes du brouillon et,
# après confirmation (sauf -y), fusionne brouillon/<nom> dans master en un
# seul commit, pousse master sur puck (qui construit et met en ligne le site)
# puis sur GitHub, et retire le brouillon : branche supprimée sur puck (ce qui
# l'enlève de /brouillons/) et en local.
#
# Le message du commit s'écrit dans l'éditeur, proposé à partir du titre de
# la note ; -m le donne directement (plusieurs -m font plusieurs paragraphes,
# comme pour git commit).
set -euo pipefail

cd "$(dirname "$0")"

usage() {
    sed -n 's/^#   //p' "$0" >&2
    exit 2
}

OUI=0
MESSAGE=()
while getopts ym: opt; do
    case $opt in
        y) OUI=1 ;;
        m) MESSAGE+=(-m "$OPTARG") ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage

NOM=$1
BRANCHE=brouillon/$NOM

erreur() { echo "publie-brouillon : $*" >&2; exit 1; }

git diff --quiet && git diff --cached --quiet || erreur "l'arbre de travail a des modifications non commitées"
git show-ref --quiet "refs/heads/$BRANCHE" || erreur "pas de branche $BRANCHE"

# master local doit être celui de puck, et la branche locale contenir tout ce
# qui a été poussé du brouillon (depuis une autre machine par exemple).
git fetch --quiet puck master
[ "$(git rev-parse master)" = "$(git rev-parse puck/master)" ] ||
    erreur "master local et puck/master diffèrent : mettre master à jour d'abord"
DISTANT=$(git ls-remote --heads puck "$BRANCHE" | cut -f1)
if [ -n "$DISTANT" ]; then
    git cat-file -e "$DISTANT" 2>/dev/null && git merge-base --is-ancestor "$DISTANT" "$BRANCHE" ||
        erreur "puck a des commits de $BRANCHE absents de la branche locale"
fi

mot_cle() {
    git show "$BRANCHE:$2" | sed -n "s/^#+$1:[[:space:]]*//p" | head -1
}

# Notes ajoutées ou modifiées par le brouillon.
NOTES=()
for d in $(git diff --name-only "master...$BRANCHE" -- blog blog-en | cut -d/ -f1,2 | sort -u); do
    git cat-file -e "$BRANCHE:$d/index.org" 2>/dev/null && NOTES+=("$d")
done
[ ${#NOTES[@]} -gt 0 ] || erreur "le brouillon ne contient aucune note"

echo "Notes du brouillon $NOM :"
TITRE=""
for d in "${NOTES[@]}"; do
    t=$(mot_cle TITLE "$d/index.org")
    printf '  %-50s %s (%s)\n' "$d" "$t" "$(mot_cle DATE "$d/index.org")"
    case $d in
        blog/*) [ -n "$TITRE" ] || TITRE=$t ;;
        blog-en/*)
            o=$(mot_cle ORIGINAL "$d/index.org")
            if [ -z "$o" ]; then
                echo "    (pas de #+ORIGINAL : publiée sans lien vers une note française)"
            elif ! git cat-file -e "$BRANCHE:blog/$o/index.org" 2>/dev/null; then
                erreur "$d : #+ORIGINAL $o n'est pas une note de blog/"
            fi ;;
    esac
done
AUTRES=$(git diff --name-only "master...$BRANCHE" -- . ':!blog' ':!blog-en')
if [ -n "$AUTRES" ]; then
    echo "Autres fichiers modifiés :"
    sed 's/^/  /' <<<"$AUTRES"
fi
for d in "${NOTES[@]}"; do
    case $d in
        blog/*) echo "Adresse : https://stephane-adjemian.fr/posts/${d#blog/}/" ;;
        blog-en/*) echo "Adresse : https://stephane-adjemian.fr/en/posts/${d#blog-en/}/" ;;
    esac
done

if [ "$OUI" != 1 ]; then
    read -r -p "Publier ? [o/N] " r
    [[ $r =~ ^[oOyY]$ ]] || { echo "Rien n'a été fait."; exit 0; }
fi

git switch --quiet master
if ! git merge --squash --quiet "$BRANCHE"; then
    erreur "conflits dans la fusion : les résoudre puis commiter sur master, ou les abandonner (git reset --merge)"
fi
if [ ${#MESSAGE[@]} -gt 0 ]; then
    git commit --quiet "${MESSAGE[@]}"
elif [ -t 0 ]; then
    # L'éditeur s'ouvre sur un titre proposé ; le paragraphe reste à écrire.
    git commit --quiet --edit -m "Ajoute la note « ${TITRE:-$NOM} »"
else
    git reset --quiet --merge
    erreur "pas de terminal pour écrire le message : utiliser -m"
fi
echo "Commit sur master : $(git log --oneline -1)"

git push puck master
git push github master

git push puck --delete "$BRANCHE"
git branch --quiet -D "$BRANCHE"
echo "Brouillon $NOM publié et retiré."
