# À sourcer depuis la racine du worktree : deux sorties de closure pour sample-app, l'une saine, l'autre avec un refus (go.sum modifié).
# CLOSURE_ESSAI (somme courte sous en-vigueur/) et REFUS_ESSAI : autre binaire et son nombre de refus ; par défaut, celui de l'image publiée.
# Réseau : proxy.golang.org et registry.npmjs.org. Empreintes attendues : celles du pod du 23/12/2026 (journal-essai.txt).
fermetures_essai() { # <dossier neuf> : écrit saine/ et refusee/
  local t=$1 r=$HOME/.cache/supply-chain-argo-l3/remplacant-go m=$HOME/.cache/supply-chain-argo-l3/tache/forgejo/sample-app.git x c
  local go5=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.5.linux-amd64
  local commit=6391fd437f26696847041be3226bbbf633f55a2f paquets='[{"type": "gomod"}, {"type": "npm", "path": "web"}]' gi no py
  . "$r/image-prefetch/chemins.env"
  for x in saine refusee; do
    mkdir -p "$t/src-$x"; git clone -q "$m" "$t/src-$x/sample-app"; git -C "$t/src-$x/sample-app" checkout -q --detach "$commit"
    [ $x = saine ] || sed -i '0,/ h1:/s/ h1:./ h1:A/' "$t/src-$x/sample-app/go.sum"
    c=0; env -u GOROOT CLOSURE_GIT="$gi/bin/git" CLOSURE_NPM_CLI="$no/lib/node_modules/npm/bin/npm-cli.js" SOURCE_DATE_EPOCH="$(git -C "$t/src-$x/sample-app" log -1 --format=%ct)" \
      PATH="$go5/bin:$no/bin:/usr/bin:/bin" "$r/en-vigueur/closure-${CLOSURE_ESSAI:-a1f65bbb}" fetch "$t/src-$x/sample-app" "$t/$x" "$paquets" > "$t/$x.txt" 2>&1 || c=$?
    egal "closure, $x : code" "$c" "$([ $x = saine ] && echo 0 || echo 2)"
  done
  egal "refus : nombre" "$(jq '.refused | length' "$t/refusee/closure.json")" "${REFUS_ESSAI:-1}"
  egal bom.json "$(sha256sum < "$t/saine/bom.json" | cut -c1-64)" c506711358ce5f08178c6544dd58837195530ae396468ff7c89e4a821390580f
  egal bom.spdx.json "$(sha256sum < "$t/saine/bom.spdx.json" | cut -c1-64)" 1270c99aff6f152dc035bec775193d7087f4322913e847544ea05533625e4bf2
  egal closure.json "$(sha256sum < "$t/saine/closure.json" | cut -c1-64)" 7fcd4ed9352ff9144573f37ac7b35c8c359f90993bc90aa11f3647245b2b05b2
}
