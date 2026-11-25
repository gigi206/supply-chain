"""Bout en bout, registre jetable : enveloppes réellement signées (clé d'essai), vrai cosign, vrai Kyverno et vrai ec, sur la même image au
même moment. L'attendu est le verdict du vrai ec (politique du service) ; l'oracle Rego, qui servait jusqu'ici, est comparé à lui aussi.
Usage : par bout.sh parite [motif] (PORTE_ZOT, PORTE_COSIGN ; unshare -rnmp). Binaire de l'enveloppe : PORTE_BIN."""
import base64, collections, copy, hashlib, importlib.util, json, os, pathlib, re, subprocess, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
MOTIF = sys.argv[2] if len(sys.argv) > 2 else ""
V, BIN = "1.20.0", os.environ.get("PORTE_BIN", str(C / "bin/porte"))
sys.argv[1:] = [str(C), V]


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


z, p = charger("zone"), charger("parite_image")
k, cal = p.k, p.cal
BRIQUE = ICI.parents[1] / "bricks/08-trust-plane/politique/porte"


class Banc:
    def __init__(self, dossier="travail-bout"):
        self.o = z.outils()
        self.z = z.Zone(C / dossier, self.o["zot"])
        d = self.z.d
        for x in ("home", "tmp", "regles", "donnees"):
            (d / x).mkdir()
        p.gen.generer("regles_image", d / "politiques")
        (d / "regles/porte.rego").write_bytes((BRIQUE / "porte.rego").read_bytes())
        (d / "donnees/taches.yml").write_bytes((BRIQUE / "taches.yml").read_bytes())
        t = (BRIQUE / "policy.yaml").read_text()
        for a, b in (("/politique/policy/", f"{cal.BIBLIO}/"), ("/etc/porte/regles", f"{d}/regles"), ("/etc/porte/donnees", f"{d}/donnees")):
            assert a in t, a
            t = t.replace(a, b)
        (d / "policy.yaml").write_text(t)
        self.cle = self.z.cle("chains")
        self.z.cle("autre")
        self.vus, self.signes = set(), {}

    def enveloppe(self, e, cle="chains"):
        e = k.pret(e)
        genre = e.pop("_genre", None) if isinstance(e, dict) else None
        b = json.dumps(e).encode()
        h = (cle, genre, hashlib.sha256(b).hexdigest())
        if h not in self.signes:
            self.signes[h] = self.z.dsse(cle, b, *([genre] if genre else []))
        return self.signes[h]

    def poser(self, ref, enonces, sig=0):
        depot, d = ref.split("@")
        hote, nom = depot.split("/", 1)
        if hote != z.REG or not re.fullmatch(r"[a-z0-9._-]+(/[a-z0-9._-]+)*", nom):
            return
        for suffixe, l in (("att", enonces), ("sig", [1] * sig)):
            cle = (nom, d, suffixe)
            if l:
                self.vus.add(cle)
                self.z.att(nom, d, [x if isinstance(x, dict) and "payloadType" in x else self.enveloppe(x) for x in l]) if suffixe == "att" else self.z.sig(nom, d, ["chains"])
            elif cle in self.vus:
                self.vus.discard(cle)
                self.z.efface(nom, f"sha256-{d[7:]}.{suffixe}")

    def preparer(self, c):
        for nom, d, s in list(self.vus):
            if s == "att" and f"{z.REG}/{nom}@{d}" not in {*c["fermetures"], c["ref"]}:
                self.vus.discard((nom, d, s))
                self.z.efface(nom, f"sha256-{d[7:]}.{s}")
        self.poser(c["ref"], c["enonces"], 1 if c["signatures"] else 0)
        for r, l in c["fermetures"].items():
            self.poser(r, l)

    def env(self):
        d = self.z.d
        return {"PATH": "/usr/bin:/bin", "HOME": str(d / "home"), "TMPDIR": str(d / "tmp")}

    def ec(self, c, cle="chains.pub"):
        d = self.z.d
        x = {"name": "app", "containerImage": c["ref"]}
        if c["source"]:
            x["source"] = c["source"]
        r = subprocess.run([str(C / "bin/ec"), "validate", "image", "--images", json.dumps({"components": [x]}), "--public-key", str(d / cle), "--policy", str(d / "policy.yaml"), "--ignore-rekor", "--info",
                            "--show-successes", "--output", "json", "--strict=false"], capture_output=True, text=True, timeout=300,
                           env={**self.env(), "SSL_CERT_FILE": str(self.z.ca), "SIGSTORE_REKOR_PUBLIC_KEY": str(d / cle), "EC_CACHE": "false"})
        try:
            y = json.loads(r.stdout)["components"][0]
            return {"refus": {(v["metadata"]["code"], str(v["metadata"].get("term", ""))) for v in y.get("violations") or []}, "avertis": {(v["metadata"]["code"], str(v["metadata"].get("term", ""))) for v in y.get("warnings") or [] if "code" in v.get("metadata", {})},
                    "att": len(y.get("attestations") or []), "sig": len(y.get("signatures") or []), "json": r.stdout, "err": r.stderr[-300:]}
        except (ValueError, KeyError, IndexError, TypeError):
            return {"refus": {("ec en erreur", "")}, "avertis": set(), "att": -1, "sig": -1, "json": "", "err": (r.stdout + r.stderr)[-300:]}

    def porte(self, c, cle="chains.pub"):
        d = self.z.d
        s = c["source"].get("git", {})
        r = subprocess.run([BIN, "juger", "-kyverno", str(C / f"bin/kyverno-{V}"), "-politiques", str(d / "politiques"), "-image", c["ref"], "-cosign", self.o["cosign"], "-cle", str(d / cle), "-ca", str(self.z.ca)]
                           + (["-url", s["url"], "-revision", s["revision"]] if s else []), capture_output=True, text=True, timeout=300, env=self.env())
        try:
            v = json.loads(r.stdout)
        except ValueError:
            return set(), set(), {}, f"verdict illisible {r.stdout[-100:]} {r.stderr[-200:]}", {}
        if {"admis": 0, "refus": 1, "panne": 3}.get(v["verdict"]) != r.returncode:
            return set(), set(), {}, f"code {r.returncode} pour {v['verdict']}", v
        if v["verdict"] == "panne":
            return set(), set(), {}, v["motif"], v
        if x := p.couvert(v):
            return set(), set(), {}, "KO " + x, v
        t = collections.defaultdict(set)
        for j in ("violations", "avertissements"):
            for y in v[j]:
                t[y["code"]].add(y.get("terme", ""))
        return {y["code"] for y in v["violations"]}, {y["code"] for y in v["avertissements"]}, t, "", v, r.stdout


def substituer(c, rep):
    t = json.dumps(c)
    for a, b in rep.items():
        t = t.replace(a, b)
    return json.loads(t)


def horodatage(json_ec):
    """Extraction de horodatage.sh (motif recopié du script, contrôlé par main) : signatures des attestations."""
    return [m for m in re.findall(r'"predicateType":"[^"]*",(?:"predicateBuildType":"[^"]*",)?"signatures":\[\{"keyid":"[^"]*","sig":"([^"]*)"', json_ec)]


INTEGRES = {"builtin.image.signature_check"}   # ici : porte.image_signature


def main():
    b = Banc("travail-bout-" + (MOTIF[:6] if re.match("admis|devant|lecture", MOTIF.lstrip("^")) else "ecrits"))
    img = {n: b.z.image(depot.split("/", 1)[1], f"image {n}")[7:] for n, depot in (("D", k.DEPOT), ("F", k.DF), ("FD", k.DFD))}
    rep = {k.D: img["D"], k.F: img["F"], k.FD: img["FD"]}
    if MOTIF == "admis":   # cas altérés que l'oracle et l'enveloppe admettent : les seuls où le vrai ec pourrait être plus strict qu'elle
        fige = json.loads((ICI / "ecarts-image.json").read_text())
        cas = {n: substituer(c, rep) for n, c in k.tous(C, cal.enonces).items() if ":" in n and not n.startswith("reel:") and fige.get(n, ["IDENTIQUE"])[0] in ("IDENTIQUE", "AVERTIS", "TERMES")}
    elif MOTIF.startswith("devant"):   # abîmée et plus récente, devant une bonne, admise ou non par l'oracle : une attestation tue ne se voit qu'ici
        cas = {n: substituer(c, rep) for n, c in k.tous(C, cal.enonces).items() if n.startswith("devant:") and re.search(MOTIF[7:], n)}
    else:
        cas = {n: substituer(c, rep) for n, c in k.ecrits().items() if re.search(MOTIF, n)}
    oracle = cal.oracle({n: k.entree_oracle(c) for n, c in cas.items()}, b.z.d)
    if MOTIF == "admis":
        cas = {n: c for n, c in cas.items() if not oracle[n]["refus"]}
    h = subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip()
    print(f"# {h} ; {len(cas)} cas, enveloppe {hashlib.sha256(pathlib.Path(BIN).read_bytes()).hexdigest()[:16]}", flush=True)
    classes, versus, horo = collections.Counter(), collections.Counter(), collections.Counter()
    for n, c in cas.items():
        b.preparer(c)
        e = b.ec(c)
        r = b.porte(c)
        refus = {x[0] for x in e["refus"]} - INTEGRES
        cl = p.classer({"refus": {x for x in e["refus"] if x[0] not in INTEGRES}, "avertis": e["avertis"]}, *r[:4])
        if not r[3] and e["att"] > len(r[4].get("attestations") or []):
            cl = f"KO COMPTE ({cl})"   # ec lit une attestation que nous n'avons pas vue
        # L'oracle face au vrai ec : codes
        oc = {x[0] for x in oracle[n]["refus"]}
        v = "ORACLE-EGAL" if oc == refus else "ORACLE-PLUS-STRICT" if oc and not refus else "ORACLE-PERMISSIF" if refus and not oc else "ORACLE-AUTRES-CODES"
        # Horodatage : mêmes signatures lues dans la sortie d'ec et dans notre verdict, par le motif du script
        s1, s2 = sorted(horodatage(e["json"])), sorted(horodatage(json.dumps(r[4], separators=(",", ":"))))
        horo["panne" if r[3] else "égales" if s1 == s2 else "différentes"] += 1
        classes[cl] += 1
        versus[v] += 1
        if cl != "IDENTIQUE" or v != "ORACLE-EGAL" or (s1 != s2 and not r[3]):
            print(f"{cl}|{v}|{n}|ec {sorted(refus)} ({e['att']} att, {e['sig']} sig)|ici {sorted(r[0])}|oracle {sorted(oc)}|horodatage {len(s1)}/{len(s2)}|{r[3][:160]}|{e['err'][-120:] if 'ec en erreur' in refus else ''}", flush=True)
    print("BILAN|" + "|".join(f"{a} {x}" for a, x in sorted(classes.items())))
    print("BILAN|" + "|".join(f"{a} {x}" for a, x in sorted(versus.items())))
    print("BILAN|signatures pour l'horodatage : " + "|".join(f"{a} {x}" for a, x in sorted(horo.items())))
    b.z.fin()
    sys.exit(any(a.startswith("KO") or a == "PERMISSIF" for a in classes))


if __name__ == "__main__":
    main()
