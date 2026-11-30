import sys
src = open("poc/bricks/06-deb-sbuild/s6b.sh", encoding="utf-8").read().splitlines()
corps = "\n".join(src[503:804]) + "\n"   # l. 504 (v()) à 804 (fin d'etape_lire_vsa)
rep = [
    ('"$h06/rejeu/politique-replay-deb.md"', '"$h/rejeu/politique-replay-deb-go.md"'),
    ("poc/bricks/06-deb-sbuild/rejeu/politique-replay-deb.md", "poc/bricks/07d-deb-go126/rejeu/politique-replay-deb-go.md"),
    ("poc/bricks/06-deb-sbuild/rejeu/vsa_deb.py", "poc/bricks/07d-deb-go126/rejeu/vsa_deb.py"),
    ("$h06/rejeu/", "$h/rejeu/"),
    ('git -C "$h06"', 'git -C "$h"'),
    ("$h06/../10-independent-replay", "$h/../10-independent-replay"),
    ("s6b-rebuild.log", "e9-rebuild.log"),
    ("s6b-vsa", "e9-vsa"),
    ("python3 -I verifier_deb.py '$DEB_SUJET' '$INVOCATION' '$URL_TSA' /home/replay/s6b/trixie-amd64.tar\"",
     "python3 -I verifier_deb.py '$DEB_SUJET' '$INVOCATION' '$URL_TSA' /home/replay/s6b/trixie-amd64-go.tar\""),
    # pas de rm sur une expansion de variable (règle du propriétaire) : chemins littéraux sous ~/.cache/supply-chain-poc/07d/e9
    ('rm -rf -- "${x:?}" && mkdir -p "$x/layout" && chmod 0700 "$x"',
     'vider ~/.cache/supply-chain-poc/07d/e9/transport && mkdir -p "$x/layout" && chmod 0700 "$x"'),
    ('git -C "$x/git" bundle create -q "$x/sample-app.bundle" --all < /dev/null && rm -rf -- "${x:?}/git"',
     'git -C "$x/git" bundle create -q "$x/sample-app.bundle" --all < /dev/null && vider ~/.cache/supply-chain-poc/07d/e9/transport/git'),
    ('  rm -rf -- "${x:?}"\n}\n\netape_verifier', '  vider ~/.cache/supply-chain-poc/07d/e9/transport\n}\n\netape_verifier'),
    ('transporter_r4 "$c"; rm -f -- "${c:?}"', 'transporter_r4 "$c"; vider ~/.cache/supply-chain-poc/07d/e9/rebuild-repetition.sh'),
    ('  rm -rf -- "${x:?}" && mkdir -p "$x" && chmod 0700 "$x"\n  cp "$1"', '  vider ~/.cache/supply-chain-poc/07d/e9/r5 && mkdir -p "$x" && chmod 0700 "$x"\n  cp "$1"'),
    ("  sur 'cd /home/replay/s6b/r5 && tar -xf r5.tar && rm r5.tar && sha256sum vsa_deb.py politique-replay-deb.md'\n  rm -rf -- \"${x:?}\"",
     "  sur 'cd /home/replay/s6b/r5 && tar -xf r5.tar && rm r5.tar && sha256sum vsa_deb.py politique-replay-deb.md'\n  vider ~/.cache/supply-chain-poc/07d/e9/r5"),
    ('transporter_r5 "$x/politique-replay-deb.md"; rm -rf -- "${x:?}"', 'transporter_r5 "$x/politique-replay-deb.md"; vider ~/.cache/supply-chain-poc/07d/e9/politique'),
    ('rm -rf -- "${x:?}" && (umask 077 && mkdir -p "$x")', 'vider ~/.cache/supply-chain-poc/07d/e9/pousser && (umask 077 && mkdir -p "$x")'),
    ("trap 'rm -rf -- \"${T:?}/pousser\"' EXIT", "trap 'vider ~/.cache/supply-chain-poc/07d/e9/pousser' EXIT"),
    ('  oras manifest push "${a[@]}" "$ZOT/$DEPOT_VSA@$m" "$x/manifeste.json" 2>&1 | tail -1\n  rm -rf -- "${x:?}"',
     '  oras manifest push "${a[@]}" "$ZOT/$DEPOT_VSA@$m" "$x/manifeste.json" 2>&1 | tail -1\n  vider ~/.cache/supply-chain-poc/07d/e9/pousser'),
    ('  rm -f "$x/entrees.txt"', '  vider ~/.cache/supply-chain-poc/07d/e9/transport/entrees.txt'),
    # essai de VSA : le délai de 24 h est déjà écoulé (fin du build le 27/11 à 16:13:44Z) ; 2 refus attendus, et Go du domaine 1.26.10
    ("  # la répétition (lien établi). Attendu : refus, exactement sur les trois conditions que la répétition ne peut pas tenir (lien\n  # établi au départ et à la fin, délai de 24 h), et aucun énoncé écrit",
     "  # la répétition (lien établi). Attendu (07d : délai de 24 h déjà écoulé) : refus, exactement sur les deux conditions que la\n  # répétition ne peut pas tenir (lien établi au départ et à la fin), délai tenu, Go du domaine go1.26.10, et aucun énoncé écrit"),
    ('[ "$k" = 3 ] && [ "$(grep -c', '[ "$k" = 2 ] && [ "$(grep -c'),
    ("     && grep -q '^KO   timeVerified .* au moins 24 h' <<< \"$o\"; then\n    echo \"bilan : refus attendu (3 KO : lien établi au départ et à la fin, délai), énoncé construit mais non écrit, clé présente\"",
     "     && grep -q '^OK   timeVerified .* au moins 24 h' <<< \"$o\" && grep -q '\"go\": \"go1.26.10\"' <<< \"$o\"; then\n    echo \"bilan : refus attendu (2 KO : lien établi au départ et à la fin ; délai tenu ; go1.26.10), énoncé construit mais non écrit, clé présente\""),
    ('rm -f "$T/lire.out" "$T/lire.err" "$T/lire.trace"',
     'vider ~/.cache/supply-chain-poc/07d/e9/lire.out; vider ~/.cache/supply-chain-poc/07d/e9/lire.err; vider ~/.cache/supply-chain-poc/07d/e9/lire.trace'),
]
for a, b in rep:
    n = corps.count(a)
    if n < 1:
        sys.exit(f"absent : {a[:80]}")
    corps = corps.replace(a, b)
tete = open(sys.argv[1], encoding="utf-8").read()
queue = open(sys.argv[2], encoding="utf-8").read()
open("poc/bricks/07d-deb-go126/rejeu-go-4.sh", "w", encoding="utf-8").write(tete + corps + queue)
print("écrit")
