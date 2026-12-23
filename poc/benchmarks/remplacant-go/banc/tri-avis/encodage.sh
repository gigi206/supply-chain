#!/usr/bin/env bash
# TA-11 : git de l'image ouvre-t-il le module gconv nommé par le dépôt ? Aucune entrée fautive : texte ordinaire, seul le jeu est choisi.
# Usage : bash encodage.sh <dossier neuf> <racine dépliée de l'image>
set -u
W=$1 R=$2; g=$(ls -d "$R"/nix/store/*-git-minimal-*/bin/git | sed "s#^$R##"); mkdir -p "$W"
export GIT_CONFIG_NOSYSTEM=1 HOME=$W GIT_AUTHOR_NAME=banc GIT_AUTHOR_EMAIL=banc@example.invalid GIT_COMMITTER_NAME=banc GIT_COMMITTER_EMAIL=banc@example.invalid
echo "git : $g ; iconv_open nommé par git : $(objdump -T "$g" | grep -c iconv_open)"
for jeu in aucun ISO-2022-CN-EXT IBM1390; do
  s=$W/$jeu; git init -q "$s"; echo bonjour > "$s/f.txt"
  [ $jeu = aucun ] || { echo "f.txt text working-tree-encoding=$jeu" > "$s/.gitattributes"; git -C "$s" config i18n.commitEncoding $jeu; }
  h=$(git -C "$s" hash-object -w --no-filters f.txt); git -C "$s" update-index --add --cacheinfo "100644,$h,f.txt"
  [ $jeu = aucun ] || { a=$(git -C "$s" hash-object -w --no-filters .gitattributes); git -C "$s" update-index --add --cacheinfo "100644,$a,.gitattributes"; }
  c=$(printf 'message\n' | git -C "$s" commit-tree "$(git -C "$s" write-tree)"); git -C "$s" update-ref refs/heads/x "$c"
  git -C "$s" symbolic-ref HEAD refs/heads/x
  strace -f -qq -e trace=openat,open -o "$W/$jeu.clone" "$g" clone --quiet --no-checkout "$s" "$W/$jeu.c" 2>&1
  strace -f -qq -e trace=openat,open -o "$W/$jeu.checkout" "$g" -C "$W/$jeu.c" checkout --quiet --detach "$c" 2>&1; r1=$?
  strace -f -qq -e trace=openat,open -o "$W/$jeu.log" "$g" -C "$W/$jeu.c" log -1 --format=%ct > /dev/null 2>&1; r2=$?
  for e in clone checkout log; do echo "$jeu, $e : modules gconv ouverts : $(grep -oE 'gconv/[A-Za-z0-9_-]+\.so[^,]*, [^)]*\) = [0-9]+' "$W/$jeu.$e" | cut -d'"' -f1 | sort -u | tr '\n' ' ')"; done
  echo "$jeu : checkout code $r1, log code $r2"
done
