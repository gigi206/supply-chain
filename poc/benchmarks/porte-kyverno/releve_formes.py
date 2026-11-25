"""Relevé : toutes les provenances SLSA v1 des caches (lecture seule), dédoublonnées, face à image.forme et à l'oracle. Un refus de forme
d'une provenance émise par la plateforme serait un faux refus. Les dossiers « banc-* » portent des altérations voulues.
Local. Usage : unshare -rn /usr/bin/python3 -I releve_formes.py <cache> <version> <dossier lu>…"""
import base64, collections, hashlib, importlib.util, json, pathlib, shutil, subprocess, sys

ICI, C, V, LUS = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3:]
NOMS = ("att", "provenance", "enveloppes", "intoto")


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def valeurs(f):
    t = f.read_text(errors="replace")
    try:
        return [json.loads(t)]
    except ValueError:
        l = []
        for x in t.splitlines():
            try:
                l.append(json.loads(x))
            except ValueError:
                pass
        return l


def enonces(v):
    """Énoncés v1 trouvés à toute profondeur : enveloppes DSSE, ou énoncés nus."""
    if isinstance(v, dict):
        if isinstance(v.get("payload"), str):
            try:
                yield from enonces(json.loads(base64.b64decode(v["payload"])))
            except ValueError:
                pass
        if v.get("predicateType") == "https://slsa.dev/provenance/v1" and isinstance(v.get("subject"), list) and v["subject"]:
            yield v
        else:
            for w in v.values():
                yield from enonces(w)
    elif isinstance(v, list):
        for w in v:
            yield from enonces(w)


def main():
    p = charger("parite_image")
    t = C / "travail-releve"
    shutil.rmtree(t, ignore_errors=True)
    t.mkdir()
    p.gen.generer("regles_image", t / "politiques")
    vus, ou = {}, collections.defaultdict(list)
    for d in LUS:
        for f in sorted(x for x in pathlib.Path(d).rglob("*") if x.is_file() and not x.is_symlink() and x.suffix in (".json", ".jsonl") and any(n in x.name for n in NOMS) and x.stat().st_size < 8_000_000):
            for v in valeurs(f):
                for e in enonces(v):
                    h = hashlib.sha256(json.dumps(e, sort_keys=True).encode()).hexdigest()[:12]
                    vus[h] = e
                    ou[h].append(str(f.relative_to(d)))
    cas, champs, n_taches, genre, sans_meta, nt = {}, collections.Counter(), 0, {}, collections.Counter(), collections.Counter()
    for h, e in vus.items():
        s = next((s for s in e["subject"] if isinstance(s.get("digest"), dict) and "sha256" in s["digest"]), None)
        if not s:
            continue
        bd = e["predicate"].get("buildDefinition", {})
        src = {}
        for d in bd.get("resolvedDependencies") or []:
            if str(d.get("uri", "")).startswith("git+") and "sha1" in (d.get("digest") or {}):
                src = {"git": {"url": d["uri"][4:], "revision": d["digest"]["sha1"]}}
            if d.get("name") == "pipelineTask" and "content" in d:
                x = json.loads(base64.b64decode(d["content"]))
                n_taches += 1
                nt[h] += 1
                if "metadata" not in x:
                    sans_meta[h] += 1
                champs.update("tâche sans " + k for k in ("metadata", "spec", "status") if k not in x)
                champs.update("tâche, clé " + k for k in x)
                champs.update("étiquette absente " + k for k in ("tekton.dev/pipelineTask", "tekton.dev/task") if k not in x.get("metadata", {}).get("labels", {}))
                for r in x.get("status", {}).get("results", []):
                    champs.update(["résultats"] + [f"résultat sans {k}" for k in ("name", "type", "value") if k not in r] + [f"résultat de type {r.get('type')}, valeur {type(r.get('value')).__name__}"])
                for r in x.get("spec", {}).get("params", []):
                    champs.update(["paramètres"] + [f"paramètre sans {k}" for k in ("name", "value") if k not in r] + [f"paramètre, valeur {type(r.get('value')).__name__}"])
                for r in x.get("status", {}).get("conditions", []):
                    champs.update(["conditions"] + [f"condition sans {k}" for k in ("type", "status") if k not in r])
        ex = bd.get("externalParameters", {})
        genre[h] = bd.get("buildType", "?").rsplit("/", 2)[-1] + " " + ("+".join(sorted(k for k in ex["runSpec"] if k in ("pipelineRef", "pipelineSpec", "taskRef", "taskSpec"))) if "runSpec" in ex else "sans runSpec")
        m = e["predicate"].get("runDetails", {}).get("metadata", {})
        champs.update([f"provenance sans {k}" for k in ("finishedOn", "startedOn", "invocationId") if k not in m])
        champs.update(f"date de forme {'stricte' if len(m[k]) == 20 and m[k][-1] == 'Z' else 'autre'}" for k in ("finishedOn", "startedOn") if k in m)
        cas[h] = p.k.cas([e], source=src, fermetures={}, ref=f"{s['name'].split('@')[0]}@sha256:{s['digest']['sha256']}")
    h = subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip()
    print(f"# {h} ; {len(vus)} énoncés v1 distincts, {len(cas)} à sujet sha256, {n_taches} TaskRuns signés")
    for k, n in sorted(champs.items()):
        print(f"  {n:5}  {k}")
    for h, n in sorted(sans_meta.items()):
        print(f"  SANS METADATA|{n} tâche(s) sur {nt[h]}|{h}|{genre[h]}|{ou[h][0]} (+{len(ou[h]) - 1})")
    o = p.cal.oracle({n: p.k.entree_oracle(c) for n, c in cas.items()}, t)
    b, detail = collections.Counter(), collections.Counter()
    for n, c in cas.items():
        r = p.juger(t, n, c)
        viol, _, termes, panne = r[:4]
        f = "forme refusée (" + "".join(sorted(termes["image.forme"])) + ")" if "image.forme" in viol else "panne" if panne else "forme admise"
        banc = all("banc-" in x for x in ou[n])
        b["banc" if banc else "plateforme", f] += 1
        detail["banc" if banc else "plateforme", genre[n], f, p.classer(o[n], *r[:4])] += 1
        detail["banc" if banc else "plateforme", genre[n], f, "tâches contrôlées"] += nt[n] if f == "forme admise" else 0
        refus = sorted(x[0] for x in o[n]["refus"])
        if f != "forme admise":
            print(f"{'banc' if banc else 'PLATEFORME'}|{n}|{f}|{genre[n]}|oracle {refus}|{ou[n][0]} (+{len(ou[n]) - 1})|{panne[:120]}")
        elif p.classer(o[n], *r[:4]) != "IDENTIQUE":
            print(f"ECART {p.classer(o[n], *r[:4])}|{n}|{genre[n]}|oracle {refus}|ici {sorted(viol)}|{ou[n][0]}")
    for k, n in sorted(detail.items()):
        if n:
            print(f"DETAIL|{'|'.join(k)}|{n}")
    print("BILAN|" + "|".join(f"{a} {f} {n}" for (a, f), n in sorted(b.items())))


main()
