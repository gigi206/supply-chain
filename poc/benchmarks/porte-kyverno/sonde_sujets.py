"""Sonde K10 à K13 : les attestations que cosign tait parce qu'il n'en lit pas l'énoncé ou le sujet (contrôle des sujets, --check-claims).
Chaque image porte une bonne attestation et une autre ; on compte ce qui est rendu. Usage : par bout.sh sujets."""
import pathlib

ICI = pathlib.Path(__file__).resolve().parent
src = (ICI / "sonde_cosign.py").read_text()
base = src[:src.index("\nn_img = 0\n")]   # registre, clés, cosign, énoncé ; pas les essais K1 à K9
m = {"__file__": str(ICI / "sonde_cosign.py")}
exec(compile(base, "sonde_cosign.py", "exec"), m)
z, zone, cosign, enonce, V1, CHAINS, AUTRE = (m[x] for x in ("z", "zone", "cosign", "enonce", "V1", "CHAINS", "AUTRE"))
AUCUN = "https://supply-chain.example/aucun-type"
CAS = {
    "temoin, deux bonnes": lambda d: zone.dsse(CHAINS, enonce(d, 2)),
    "champ inconnu au sommet": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "zut": 1}),
    "clé SUBJECT en plus": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "SUBJECT": []}),
    "PredicateType V1 sur un autre type": lambda d: zone.dsse(CHAINS, {**enonce(d, 2, "https://x/y"), "PredicateType": V1}),
    "PredicateType autre sur V1": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "PredicateType": "https://x/y"}),
    "_type v0.1": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "_type": "https://in-toto.io/Statement/v0.1"}),
    "_type inconnu": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "_type": "x"}),
    "sans _type": lambda d: zone.dsse(CHAINS, {a: b for a, b in enonce(d, 2).items() if a != "_type"}),
    "sujet : champ inconnu": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "subject": [{**enonce(d, 2)["subject"][0], "zut": 1}]}),
    "sujet : annotations": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "subject": [{**enonce(d, 2)["subject"][0], "annotations": {"a": "b"}}]}),
    "second sujet au digest nombre": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "subject": [*enonce(d, 2)["subject"], {"name": "x", "digest": {"sha256": 7}}]}),
    "autre sujet": lambda d: zone.dsse(CHAINS, enonce("sha256:" + "1" * 64, 2)),
    "predicat texte": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "predicate": "x"}),
    "predicat liste": lambda d: zone.dsse(CHAINS, {**enonce(d, 2), "predicate": []}),
    "predicat absent": lambda d: zone.dsse(CHAINS, {a: b for a, b in enonce(d, 2).items() if a != "predicate"}),
    "type absent": lambda d: zone.dsse(CHAINS, {a: b for a, b in enonce(d, 2).items() if a != "predicateType"}),
    "énoncé illisible": lambda d: zone.dsse(CHAINS, b"x"),
    "énoncé nul": lambda d: zone.dsse(CHAINS, b"null"),
    "énoncé liste": lambda d: zone.dsse(CHAINS, b"[]"),
    "autre payloadType": lambda d: zone.dsse(CHAINS, enonce(d, 2), "application/x"),
    "autre clé": lambda d: zone.dsse(AUTRE, enonce(d, 2)),
    "autre clé, énoncé illisible": lambda d: zone.dsse(AUTRE, b"x"),
}
for nom, f in CAS.items():
    d = zone.image("builds/app", nom)
    zone.att("builds/app", d, [zone.dsse(CHAINS, enonce(d, 1)), f(d)])
    ref = f"{z.REG}/builds/app@{d}"
    l = []
    for opts in ([], ["--check-claims=false"]):
        a = cosign("verify-attestation", ref, "--output", "json", "--type", AUCUN, *opts)
        b = cosign("verify-attestation", ref, "--output", "json", "--type", V1, *opts)
        types = a[2].split("found: ")[1] if "found: " in a[2] else a[2][:110]
        l.append(f"{'sans' if opts else 'avec'} contrôle : types [{types}], V1 code {b[0]}, {len(b[1])} rendue(s)" + (f", {b[2][:120]}" if b[0] else ""))
    print(f"{nom}|{'|'.join(l)}", flush=True)
zone.fin()
