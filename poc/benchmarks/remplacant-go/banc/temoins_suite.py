"""Témoins de la section 6 du cadrage rejoués en plus de temoins.py, oracle (oracle_cache.py, ou fermer.deballer) face au Go :
  N-Go-1  ligne d'archive retirée de go.sum (sample-app) : refus nommé, rien d'écrit pour le module ;
  N-Go-2  fichier modifié, puis fichier ajouté, dans vendor/ (tektoncd/chains, cache du proxy de vendor_go.py) : refus « vendor/ ne suit pas » ;
  N-Go-3  les sources ne sont jamais réécrites par « fermer » (empreinte de tout l'arbre avant et après, à chaque témoin) ;
  N-npm-1 .git.tar altéré dans une fermeture (npm-chalk), puis déballé : refus des deux côtés ;
  N-TOFU  yarn 4 sans le complément relu (yarn-traefik) : les entrées sans checksum sont refusées, jamais prises au registre ;
  E       après « env » et « injecter », zip Go puis archive npm remplacés sous deps/ par des archives VALIDES au contenu modifié (zip refait,
          tgz recompressé) : la construction sans réseau (unshare -rn) échoue, et le refus vient du contrôle contre le verrou (go.sum : « checksum
          mismatch » ; integrity : « EINTEGRITY »), pas d'une erreur de format.

Sorties de l'oracle traduites par traduction.py avant comparaison (raisons de refus comprises).

Usage : python3 -I temoins_suite.py <binaire closure> <sources de sample-app> <dossier de travail> <journal>
"""
import collections
import hashlib
import json
import pathlib
import shutil
import subprocess
import sys

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI))
import diff_fermetures as D  # noqa: E402
import traduction  # noqa: E402
import temoins as T  # noqa: E402

FERMER_PY = ICI.parent.parent / "fermetures"


def arbre(d):
    h = hashlib.sha256()
    for f in sorted(p for p in d.rglob("*") if p.is_file()):
        h.update(f.relative_to(d).as_posix().encode() + b"\0" + f.read_bytes())
    return h.hexdigest()


def fermer_deux(binaire, src, travail, nom, paquets, cache, o=None):
    o = o or {}
    avant = arbre(src)
    ro = D.lancer("oracle", binaire, src, travail / f"oracle-{nom}", paquets, cache, o)
    rg = D.lancer("go", binaire, src, travail / f"go-{nom}", paquets, cache, o)
    def lus(c, fichier, liste, raison, tr):
        f = travail / f"{c}-{nom}" / fichier
        return sorted(x["purl"] + " | " + tr(x[raison])[:60] for x in json.loads(f.read_text())[liste]) if f.exists() else []
    refus = [lus("oracle", "fermeture.json", "refus", "raison", traduction.message), lus("go", "closure.json", "refused", "reason", str)]
    return ro, rg, refus, avant == arbre(src)


def paquet_refuse(refus, outil):
    """Les refus de l'oracle sont tous dans ceux de closure, et chaque refus en plus porte la raison du paquet refusé : closure
    refuse le paquet entier, l'oracle la seule entrée fautive (cadrage-dix-sept-defauts.md, additif)."""
    plus = collections.Counter(refus[1]) - collections.Counter(refus[0])
    return not collections.Counter(refus[0]) - collections.Counter(refus[1]) and all(f" | {outil}: package " in r for r in plus)


if __name__ == "__main__":
    binaire, sample, travail, journal = (pathlib.Path(x) for x in sys.argv[1:5])
    shutil.rmtree(travail, ignore_errors=True)
    travail.mkdir(parents=True)
    lignes = []

    def noter(ok, texte):
        lignes.append(f"{'OK' if ok else 'KO'} {texte}")
        print(lignes[-1], flush=True)

    # N-Go-1 et N-Go-3 : ligne d'archive retirée de go.sum
    src = travail / "src-go-sum"
    shutil.copytree(sample, src, ignore=shutil.ignore_patterns("node_modules", "dist", "sample-app"))
    gs = src / "go.sum"
    gs.write_text("\n".join(l for l in gs.read_text().splitlines() if "/go.mod" in l) + "\n")
    cache = travail / "cache-vide"
    cache.mkdir()
    ro, rg, refus, intact = fermer_deux(binaire, src, travail, "go-sum", T.PAQUETS, cache)
    noter(ro[0] == rg[0] != 0 and paquet_refuse(refus, "gomod") and refus[0] and intact,
          f"N-Go-1 ligne d'archive retirée de go.sum : oracle {ro[0]}, go {rg[0]} ; {len(refus[0])} refus de l'oracle, {len(refus[1])} de closure {refus[0][:1]} ; sources intactes {intact}")

    # N-Go-2 : vendor/ de tektoncd/chains, fichier modifié puis fichier ajouté
    chains = D.REEL / "vendor/chains/src"
    cv = D.cache_vendor(chains, travail / "cache-vendor")
    base = D.lancer("go", binaire, chains, travail / "go-vendor-sain", [{"type": "gomod"}], cv, {})
    n_sain = len(json.loads((travail / "go-vendor-sain/closure.json").read_text())["refused"])
    for genre in ("modifie", "ajoute"):
        src = travail / f"src-vendor-{genre}"
        shutil.copytree(chains, src, symlinks=True)
        cible = next(p for p in sorted((src / "vendor/github.com").rglob("*.go")) if not p.name.endswith("_test.go"))
        if genre == "modifie":
            cible.write_bytes(cible.read_bytes() + "\n// altéré\n".encode())
        else:
            (cible.parent / "ajoute.go").write_text("package x\n")
        ro, rg, refus, intact = fermer_deux(binaire, src, travail, f"vendor-{genre}", [{"type": "gomod"}], cv)
        nouveau = [r for r in refus[1] if "vendor/ does not match" in r]
        noter(ro[0] == rg[0] != 0 and refus[0] == refus[1] and len(refus[1]) > n_sain and nouveau and intact,
              f"N-Go-2 vendor/ {genre} ({cible.relative_to(src)}) : oracle {ro[0]}, go {rg[0]} ; refus égaux {refus[0] == refus[1]} ; "
              f"{len(refus[1])} refus contre {n_sain} sans altération ; sources intactes {intact}")

    # N-npm-1 : .git.tar altéré, puis déballé (oracle : fermer.deballer ; Go : closure unpack)
    chalk = D.REEL / "git/npm-chalk"
    ferme = travail / "chalk-ferme"
    D.lancer("go", binaire, chalk / "src", ferme, [{"type": "npm"}], D.cache_de_sortie(chalk / "nous", travail / "cache-chalk"), {})
    tar = next((ferme / "deps/git").glob("*.git.tar"))
    b = bytearray(tar.read_bytes())
    import re
    m = re.search(rb"objects/[0-9a-f]{2}/[0-9a-f]{38}", bytes(b))  # en-tête du premier objet ; son contenu suit, 512 octets plus loin
    b[m.start() + 512 + 10] ^= 1  # octet du contenu (après l'en-tête zlib et celui du bloc stocké)
    tar.write_bytes(bytes(b))
    # l'oracle lit fermeture.json (clés françaises) : copie de closure.json, clés seules ramenées, valeurs inchangées
    fr = {"files": "fichiers", "path": "chemin", "size": "taille", "proof": "preuve", "refused": "refus", "reason": "raison"}
    ramener = lambda o: {fr.get(k, k): ramener(v) for k, v in o.items()} if isinstance(o, dict) else [ramener(x) for x in o] if isinstance(o, list) else o  # noqa: E731
    (ferme / "fermeture.json").write_text(json.dumps(ramener(json.loads((ferme / "closure.json").read_text())), indent=1, ensure_ascii=False) + "\n")
    po = subprocess.run([sys.executable, "-I", "-c", f"import sys; sys.path.insert(0, {str(FERMER_PY)!r}); import fermer as F; "
                         f"print(F.deballer({str(ferme)!r}, {str(travail / 'deballe-oracle')!r}))"], capture_output=True, text=True)
    pg = subprocess.run([str(binaire), "unpack", str(ferme), str(travail / "deballe-go")], capture_output=True, text=True)
    noter(po.returncode != 0 and pg.returncode != 0,
          f"N-npm-1 .git.tar altéré puis déballé : oracle {po.returncode} ({(po.stderr.strip().splitlines() or [''])[-1][:100]}) ; "
          f"go {pg.returncode} ({pg.stderr.strip()[:100]})")

    # N-TOFU : yarn 4 sans complément relu
    traefik = D.REEL / "yarn-traefik"
    ct = D.cache_de_sortie(traefik / "nous", travail / "cache-traefik")
    ro, rg, refus, intact = fermer_deux(binaire, traefik / "src", travail, "tofu", [{"type": "yarn", "path": "webui"}], ct)
    noter(ro[0] == rg[0] == 2 and paquet_refuse(refus, "yarn 2+") and refus[0] and all("conditional" in r for r in refus[0]) and intact,
          f"N-TOFU yarn 4 sans complément : oracle {ro[0]}, go {rg[0]} ; {len(refus[0])} refus de l'oracle, {len(refus[1])} de closure {refus[0][:1]} ; sources intactes {intact}")

    # E : construction sans réseau après altération sous deps/
    def tgz_modifie(b):
        """Archive npm valide, package.json changé (même nom et version), recompressée."""
        import gzip, io, tarfile
        src, out = tarfile.open(fileobj=io.BytesIO(b), mode="r:gz"), io.BytesIO()
        with tarfile.open(fileobj=out, mode="w") as dst:
            for m in src.getmembers():
                c = src.extractfile(m).read() if m.isreg() else None
                if m.name.endswith("/package.json"):
                    c = c.replace(b'"description"', b'"x-altere": true, "description"', 1) if b'"description"' in c else c + b" "
                    m.size = len(c)
                dst.addfile(m, io.BytesIO(c) if c is not None else None)
        return gzip.compress(out.getvalue())

    for genre, motif, alterer, attendu in (("zip-go", ".zip", T.zip_modifie, "checksum mismatch"), ("tgz-npm", ".tgz", tgz_modifie, "EINTEGRITY")):
        e = travail / f"e-{genre}"
        (e / "maison").mkdir(parents=True)
        shutil.copytree(sample, e / "src", ignore=shutil.ignore_patterns("node_modules", "dist", "sample-app"))
        p = json.dumps(T.PAQUETS)
        subprocess.run([str(binaire), "fetch", str(e / "src"), str(e / "sortie"), p], check=True, capture_output=True)
        subprocess.run([str(binaire), "env", str(e / "sortie"), str(e / "travail")], check=True, capture_output=True)
        subprocess.run([str(binaire), "inject", str(e / "sortie"), str(e / "src"), p], check=True, capture_output=True)
        f = next(x for x in (e / "sortie/deps").rglob("*" + motif))
        f.write_bytes(alterer(f.read_bytes()))
        node = subprocess.run(["mise", "which", "node"], capture_output=True, text=True).stdout.strip()
        go = subprocess.run(["mise", "x", "go@1.24.7", "--", "which", "go"], capture_output=True, text=True).stdout.strip()
        etape = "cd src/web && npm ci --offline --no-audit --no-fund --ignore-scripts" if genre == "tgz-npm" else \
            "cd src && go build -trimpath -buildvcs=false -o sample-app ."
        script = (f"set -e; . {e}/travail/closure.env; export PATH={pathlib.Path(node).parent}:{pathlib.Path(go).parent}:/usr/bin:/bin "
                  f"HOME={e}/maison CGO_ENABLED=0 npm_config_update_notifier=false; cd {e}; {etape}")
        p = subprocess.run(["unshare", "-rn", "bash", "-c", script], capture_output=True, text=True)
        derniere = (p.stderr.strip() or p.stdout.strip()).splitlines()
        sortie = p.stderr + p.stdout
        noter(p.returncode != 0 and attendu in sortie,
              f"E {genre} valide mais modifié sous deps/ après env : construction code {p.returncode}, « {attendu} » {'trouvé' if attendu in sortie else 'ABSENT'} "
              f"({' '.join(derniere[-2:])[:160]})")

    lignes.append(f"bilan : {sum(l.startswith('OK') for l in lignes)} tenus sur {len(lignes)}")
    print(lignes[-1])
    journal.write_text("\n".join(lignes) + "\n")
