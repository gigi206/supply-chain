"""Miroir hors ligne de yarn 1 face à son yarn.lock (mesure Y6 de cadrage-yarn1-binaire.md) : chaque archive du registre doit avoir
le sha512 de son integrity, chaque archive d'URL le sha1 du fragment de resolved ; l'archive d'une entrée git (fragment = commit)
est comparée, fichier par fichier, au dépôt cloné par le vrai git au même commit (crochets coupés). Les fichiers du miroir qui ne
répondent à aucune entrée sont listés.
Usage : python3 -I yarn1_miroir.py <yarn.lock> <dossier du miroir> <dossier de travail neuf pour les clones>"""
import base64, hashlib, io, pathlib, re, subprocess, sys, tarfile

lock, miroir, travail = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
fichiers = {f: f.read_bytes() for f in miroir.rglob("*") if f.is_file()} if miroir.is_dir() else {}
par512 = {hashlib.sha512(b).hexdigest(): f for f, b in fichiers.items()}
par1 = {hashlib.sha1(b).hexdigest(): f for f, b in fichiers.items()}
pris, comptes, ecarts = set(), {"registre": [0, 0], "url": [0, 0], "git": [0, 0]}, []
gits = []
for bloc in re.split(r"\n(?=\S)", lock.read_text()):
    m = re.search(r'^\s+resolved "([^"]+)"', bloc, re.M)
    if not m or bloc.startswith("#"):
        continue
    u = m.group(1)
    i = re.search(r'^\s+integrity "?([^"\s]+)"?', bloc, re.M)
    base, _, frag = u.partition("#")
    if u.startswith(("https://registry.yarnpkg.com/", "https://registry.npmjs.org/")):
        g = "registre"
    elif base.endswith(".git") or u.startswith("git"):
        g = "git"
    elif u.startswith("http"):
        g = "url"
    else:
        continue  # file: et ./ : pas dans le miroir
    comptes[g][0] += 1
    if g == "registre" and i and i.group(1).startswith("sha512-"):
        h = base64.b64decode(i.group(1)[7:]).hex()
        if h in par512:
            comptes[g][1] += 1; pris.add(par512[h])
        else:
            ecarts.append(f"registre sans archive au sha512 du verrou : {u}")
    elif g == "url":
        if frag in par1:
            comptes[g][1] += 1; pris.add(par1[frag])
        else:
            ecarts.append(f"URL sans archive au sha1 du verrou : {u}")
    elif g == "git":
        gits.append((base, frag))
restants = [f for f in fichiers if f not in pris]


def membres(b):
    t = tarfile.open(fileobj=io.BytesIO(b), mode="r:*")
    r = {m.name: t.extractfile(m).read() for m in t.getmembers() if m.isreg()}
    tetes = {n.split("/", 1)[0] for n in r}
    if len(tetes) == 1 and all("/" in n for n in r):
        r = {n.split("/", 1)[1]: c for n, c in r.items()}
    return r


for base, commit in gits:
    d = travail / hashlib.sha256(base.encode()).hexdigest()[:12]
    travail.mkdir(parents=True, exist_ok=True)
    env = {"PATH": "/usr/bin:/bin", "HOME": str(travail), "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0"}
    subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "clone", "-q", "--no-checkout", base, str(d)], check=True, env=env)
    subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-C", str(d), "checkout", "-q", commit], check=True, env=env)
    arbre = {str(p.relative_to(d)): p.read_bytes() for p in d.rglob("*") if p.is_file() and ".git" not in p.relative_to(d).parts}
    egal = None
    for f in list(restants):
        try:
            m = membres(fichiers[f])
        except tarfile.TarError:
            continue
        if m == arbre:
            egal = f; restants.remove(f); break
        if commit in f.name or pathlib.Path(base).stem in f.name:
            seuls_t = sorted(set(m) - set(arbre)); seuls_g = sorted(set(arbre) - set(m))
            diff = sorted(n for n in set(m) & set(arbre) if m[n] != arbre[n])
            ecarts.append(f"git {base}#{commit[:12]} face à {f.name} : {len(seuls_t)} seulement dans l'archive {seuls_t[:5]}, "
                          f"{len(seuls_g)} seulement dans le clone {seuls_g[:5]}, {len(diff)} différents {diff[:5]}")
    if egal:
        comptes["git"][1] += 1
        print(f"git {base}#{commit[:12]} : archive {egal.name} égale au clone ({len(arbre)} fichiers)")
for g, (n, ok) in comptes.items():
    print(f"{g} : {ok} sur {n} contrôlés")
for e in ecarts:
    print("ÉCART", e)
print(f"fichiers du miroir sans entrée : {len(restants)} {[f.name for f in restants][:10]}")
