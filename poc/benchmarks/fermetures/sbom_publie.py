"""SBOM signé publié, forme A (décision du propriétaire du 26/11/2026, « A : couche ») : banc À SEC, sans cluster.
bom.json devient une couche de la fermeture ; Chains la signe avec elle. Ici, rien du service ne tourne :
  - Zot jetable en TLS sous sc-stockage.poc.test:5000 (zone.py de la porte Kyverno), dans un espace réseau vide ;
  - vrai script de l'étape publier de la variante tache/publier-fermeture.yaml, sous busybox statique du nixpkgs épinglé, avec l'oras
    de mise (même binaire que l'image d'outils c7bebae2 : 2be7e2b6) ; chemins fixes du pod remplacés (liste imprimée) ;
  - Chains remplacé par une clé jetable qui écrit .sig et .att comme lui (format de cosign avant les bundles) ;
  - lecture du SBOM par lire(), modèle d'un consommateur : cosign 3.1.4 vérifie (.sig, puis .att comptées), le manifeste est tiré par
    digest, la couche bom.json par digest, et chaque empreinte du SBOM est retrouvée dans les couches tirées comme preparer-entrees.
Usage : par sbom.sh rendre | passage <n> | tout <n>   (passage et tout : unshare -rnmpf ; SBOM_ZOT, SBOM_COSIGN, SBOM_ORAS donnés par mise).
  tout : les 66 fermetures du repassage 5, chacune dans un banc neuf (Zot, clés, dossier de travail effacés entre deux), puis les
  4 énoncés réels de Chains de 74c265e7 re-signés par la clé jetable."""
import base64, difflib, hashlib, importlib.util, json, os, pathlib, re, shutil, subprocess, sys, unicodedata

ICI = pathlib.Path(__file__).resolve().parent
POC = ICI.parents[1]
SERVICE = POC / "bricks/08-trust-plane/politique/taches/publier-fermeture.yaml"
VARIANTE = ICI / "tache/publier-fermeture.yaml"
C = pathlib.Path.home() / ".cache/supply-chain-argo-l3/sbom"
A = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
BUSYBOX = "/nix/store/md5ikacq7vzcr3xxx58i2miy4iz0dipj-busybox-static-x86_64-unknown-linux-musl-1.36.1/bin/busybox"
FERMETURE, FICHIER = "application/vnd.supply-chain.deps-closure.v1", "application/vnd.supply-chain.deps-closure.file.v1"
TITRE = "org.opencontainers.image.title"
V1 = "https://slsa.dev/provenance/v1"
# (nom, sortie de fermer.py, dépôt) : passages de la tâche fermer-gomod (sample-app) et fermetures du repassage 5
ENTREES = [
    ("sample-app-3", A / "tache/passage-3/v/sortie/fermeture", "builds/fermetures/sample-app"),
    ("sample-app-4", A / "tache/passage-4/v/sortie/fermeture", "builds/fermetures/sample-app-4"),
    ("sample-app-s4b", A / "tache/passage-s4b-1/v/sortie/fermeture", "builds/fermetures/sample-app-s4b"),
    ("npm-cache", A / "fermetures/reel/npm-cache/nous", "builds/fermetures/npm-cache"),
    ("go-oras", A / "fermetures/reel/go-oras/nous", "builds/fermetures/go-oras"),
    ("php-composer", A / "fermetures/reel/img/php-composer/nous-sans-complement", "builds/fermetures/php-composer"),   # incomplète : 1 refus
]
F2 = pathlib.Path.home() / ".cache/supply-chain-poc/03/f2"   # f-1 : fermeture de Hermeto publiée par le service (74c265e7), lue seulement
SANS_FICHIERS = A / "fermetures/partie-b-fermer/java-gradle"   # partie_b_fermer.py efface deps/ après mesure (l. 92) : SBOM et fermeture.json seuls
TOUT = A / "fermetures"   # mode tout : chaque dossier qui porte un fermeture.json (66 au repassage 5, code gelé 2c396824), lu seulement
REELLE = A / "porte/reel/fermeture-74c265e7.att.jsonl"   # les 4 enveloppes de Chains de la vraie fermeture, relevées le 24/11, lues seulement
DU_BANC = {"fichiers.json"}   # écrit à la racine de la fermeture par hors_reseau_cmake.py (l. 114), pas par fermer.py


def sha(b):
    return hashlib.sha256(b).hexdigest()


def charger(nom, chemin):
    s = importlib.util.spec_from_file_location(nom, chemin)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def script(f):
    """Texte de l'étape publier, tel que Tekton l'écrit dans /tekton/scripts (sans substitution)."""
    import yaml
    t = yaml.safe_load(f.read_text().replace("@OUTILS@", "x"))
    return next(p for p in t["spec"]["steps"] if p["name"] == "publier")["script"]


def rendre():
    a, b = SERVICE.read_text(), VARIANTE.read_text()
    code = lambda t: [l for l in t.splitlines() if not l.startswith("#")]
    d = [l for l in difflib.unified_diff(code(a), code(b), "service", "variante", n=0, lineterm="") if not l.startswith(("---", "+++", "@@"))]
    print(f"publier-fermeture du service : {SERVICE.relative_to(POC.parent)}, sha256 {sha(a.encode())[:16]}")
    print(f"variante à sec : {VARIANTE.relative_to(POC.parent)}, sha256 {sha(b.encode())[:16]}")
    print(f"lignes hors commentaires : {len(code(a))} et {len(code(b))} ; changées : {len([l for l in d if l.startswith('-')])}")
    for l in d:
        print(f"  {l}")
    sa, sb = script(SERVICE), script(VARIANTE)
    print(f"script de l'étape publier : service {sha(sa.encode())[:16]}, variante {sha(sb.encode())[:16]}")


def arbre(d):
    d = pathlib.Path(d)
    return {p.relative_to(d).as_posix(): sha(p.read_bytes()) for p in sorted(d.rglob("*")) if p.is_file()}


class Refus(Exception):
    def __init__(self, code, msg):
        super().__init__(f"{code} : {msg}")
        self.code = code


class Banc:
    def __init__(self):
        self.z = charger("zone", ICI.parent / "porte-kyverno/zone.py")
        self.o = {n: os.environ[f"SBOM_{n.upper()}"] for n in ("zot", "cosign", "oras")}
        self.run = C / "run"
        shutil.rmtree(self.run, ignore_errors=True)
        self.zone = self.z.Zone(self.run / "zone", self.o["zot"])
        self.chains, self.etrangere = self.zone.cle("chains"), self.zone.cle("etrangere")
        self.home = self.run / "home"
        self.home.mkdir()
        self.bin = self.run / "bin"   # PATH du script : applets de busybox et oras, rien d'autre
        self.bin.mkdir()
        for a in subprocess.run([BUSYBOX, "--list"], capture_output=True, text=True, check=True).stdout.split():
            (self.bin / a).symlink_to(BUSYBOX)
        (self.bin / "oras").symlink_to(self.o["oras"])
        self.n = 0

    def fin(self):
        self.zone.fin()

    def ref(self, depot, d):
        return f"{self.z.REG}/{depot}@{d}"

    # --- publication : vrai script de l'étape publier ---

    def publier(self, nom, source, depot, yaml_=VARIANTE, retouche=None):
        self.n += 1
        ws = self.run / f"ws-{self.n}-{nom}"
        shutil.copytree(source, ws / "fermeture")
        if retouche:
            retouche(ws / "fermeture")
        (ws / "results").mkdir()
        (ws / "layout").mkdir()
        (ws / "zot.json").write_text('{"auths": {}}')
        s = script(yaml_)
        rempl = [("$(workspaces.sortie.path)", str(ws)), ("$(results.IMAGE_URL.path)", str(ws / "results/IMAGE_URL")),
                 ("$(results.IMAGE_DIGEST.path)", str(ws / "results/IMAGE_DIGEST")), ("/etc/ca-poc/ca.crt", str(self.zone.ca)),
                 ("/etc/zot/config.json", str(ws / "zot.json")), ("/layout/f", str(ws / "layout/f")), ("HOME=/tmp", f"HOME={self.home}")]
        for a, b in rempl:
            assert a in s, a
            s = s.replace(a, b)
        assert not re.search(r"\$\((params|workspaces|results|context|steps)\.", s), "substitution Tekton manquante"
        (ws / "script").write_text(s)
        p = subprocess.run([BUSYBOX, "sh", str(ws / "script")], capture_output=True, text=True, timeout=900,
                           env={"PATH": str(self.bin), "DEPOT": f"{self.z.REG}/{depot}"})
        sortie = " / ".join(l for l in (p.stdout + p.stderr).strip().splitlines() if l)
        d = (ws / "results/IMAGE_DIGEST").read_text() if p.returncode == 0 else None
        m = json.loads(self.zone.http("GET", f"/v2/{depot}/manifests/{d}")[2]) if d else None
        return p.returncode, sortie, d, m, ws

    def substitutions(self):
        return ["$(workspaces.sortie.path)", "$(results.IMAGE_URL.path)", "$(results.IMAGE_DIGEST.path)", "/etc/ca-poc/ca.crt -> CA du Zot jetable",
                "/etc/zot/config.json -> {\"auths\": {}}", "/layout/f", "HOME=/tmp"]

    # --- à la place de Chains : .sig et .att, clé jetable ---

    def enonce(self, depot, d, sujet=None):
        return {"_type": "https://in-toto.io/Statement/v1", "subject": [{"name": f"{self.z.REG}/{depot}", "digest": {"sha256": (sujet or d)[7:]}}],
                "predicateType": V1, "predicate": {"buildDefinition": {"buildType": "https://tekton.dev/chains/v2/slsa-tekton",
                                                                       "externalParameters": {"banc": "sbom_publie.py : clé jetable à la place de Chains"}},
                                                   "runDetails": {"builder": {"id": "https://supply-chain.example/banc/sbom"}}}}

    def signer(self, depot, d, cle=None, att=True, enveloppes=None):
        cle = cle or self.chains
        self.zone.sig(depot, d, [cle])
        if att:
            self.zone.att(depot, d, enveloppes or [self.zone.dsse(cle, self.enonce(depot, d))])

    # --- lecture du SBOM, modèle d'un consommateur ---

    def cosign(self, sous, ref, cle, *opts):
        p = subprocess.run([self.o["cosign"], sous, "--key", str(self.zone.d / f"{cle}.pub"), "--insecure-ignore-tlog", "--registry-cacert", str(self.zone.ca), *opts, ref],
                           capture_output=True, text=True, timeout=120, env={"PATH": "/usr/bin:/bin", "HOME": str(self.home)})
        l = []
        for x in p.stdout.splitlines():
            try:
                l.append(json.loads(x))
            except ValueError:
                pass
        err = next((x for x in p.stderr.splitlines() if x.startswith(("Error", "error"))), "").strip()
        return p.returncode, l, err

    def oras(self, *a):
        tty = ["--no-tty"] if a[0] == "pull" else []   # manifest fetch et blob fetch n'ont pas cette option
        return subprocess.run([self.o["oras"], *a, *tty, "--ca-file", str(self.zone.ca)], capture_output=True, timeout=600, env={"PATH": "/usr/bin:/bin", "HOME": str(self.home)})

    def lire(self, depot, d, cle=None, tirer=None):
        """Refus(code) ou bilan. Ordre : signature, attestations comptées et sujet, manifeste, couche bom.json, forme, empreintes."""
        cle, ref = cle or self.chains, self.ref(depot, d)
        c, l, err = self.cosign("verify", ref, cle, "--output", "json")
        if c or not l:
            raise Refus("SIGNATURE", err or f"code {c}, {len(l)} signature")
        l = l[0] if isinstance(l[0], list) else l
        if any(x["critical"]["image"]["docker-manifest-digest"] != d for x in l):
            raise Refus("SIGNATURE", "digest signé différent")
        try:
            n = len(json.loads(self.zone.http("GET", f"/v2/{depot}/manifests/sha256-{d[7:]}.att")[2])["layers"])
        except self.z.urllib.error.HTTPError as x:
            raise Refus("ATTESTATION", f"étiquette .att : HTTP {x.code}") from None
        c, l, err = self.cosign("verify-attestation", ref, cle, "--type", "slsaprovenance1", "--check-claims=false")
        if c:
            raise Refus("ATTESTATION", err or f"code {c}")
        if len(l) != n:
            raise Refus("COMPTE", f"{len(l)} attestation(s) vérifiée(s) pour {n} couche(s) .att")
        for e in l:
            s = json.loads(base64.b64decode(e["payload"]))
            if not any(x.get("digest", {}).get("sha256") == d[7:] for x in s.get("subject", [])):
                raise Refus("SUJET", f"sujet {[x.get('digest') for x in s.get('subject', [])]}")
        p = self.oras("manifest", "fetch", ref)
        if p.returncode or "sha256:" + sha(p.stdout) != d:
            raise Refus("MANIFESTE", p.stderr.decode(errors="replace").strip()[-200:])
        m = json.loads(p.stdout)
        if m.get("artifactType") != FERMETURE:
            raise Refus("MANIFESTE", f"artifactType {m.get('artifactType')}")
        b = [x for x in m["layers"] if x.get("annotations", {}).get(TITRE) == "bom.json"]
        if not b:
            raise Refus("SBOM_ABSENT", f"aucune couche bom.json parmi {len(m['layers'])}")
        if len(b) > 1:
            raise Refus("SBOM_DOUBLE", f"{len(b)} couches bom.json")
        b = b[0]
        p = self.oras("blob", "fetch", "--output", "-", f"{self.z.REG}/{depot}@{b['digest']}")
        if p.returncode or "sha256:" + sha(p.stdout) != b["digest"] or len(p.stdout) != b["size"]:
            raise Refus("BLOB", p.stderr.decode(errors="replace").strip()[-200:] or "octets différents du descripteur")
        o = p.stdout
        try:
            j = json.loads(o)
            assert j["bomFormat"] == "CycloneDX" and j["specVersion"] == "1.6"
        except (ValueError, KeyError, AssertionError) as x:
            raise Refus("FORME", repr(x)[:120]) from None
        # empreintes : couches tirées comme preparer-entrees (oras pull -o, chaque couche vérifiée par oras)
        t = tirer or (self.run / f"tire-{self.n}-{depot.rsplit('/', 1)[1]}")
        shutil.rmtree(t, ignore_errors=True)
        p = self.oras("pull", "-o", str(t), ref)
        if p.returncode:
            raise Refus("COUCHES", p.stderr.decode(errors="replace").strip()[-200:])
        fs = [f for f in t.rglob("*") if f.is_file() and f.relative_to(t).as_posix() != "bom.json"]
        algs = {h["alg"] for c in j.get("components", []) for h in c.get("hashes", [])}
        noms = {a: a.lower().replace("sha3-", "sha3_").replace("-", "") for a in algs}
        if any(n_ not in hashlib.algorithms_guaranteed for n_ in noms.values()):
            raise Refus("EMPREINTE", f"algorithme inconnu : {sorted(algs)}")
        connus = {a: {hashlib.new(noms[a], f.read_bytes()).hexdigest() for f in fs} for a in algs}
        tot = ok = 0
        for c in j.get("components", []):
            for h in c.get("hashes", []):
                tot += 1
                if h["content"].lower() in connus[h["alg"]]:
                    ok += 1
                else:
                    raise Refus("EMPREINTE", f"{c.get('purl') or c.get('name')} : {h['alg']} {h['content'][:16]}… absent des couches")
        # inventaire, dans l'autre sens : chaque fichier tiré sous deps/ est déclaré dans fermeture.json (chemin et sha256), et
        # réciproquement ; hors de deps/, seuls bom.json, fermeture.json et maven-sommes/ (sorties de fermer.py)
        try:
            decl = {"deps/" + x["chemin"]: x["sha256"] for x in json.loads((t / "fermeture.json").read_text())["fichiers"]}
        except (OSError, ValueError, KeyError, TypeError) as x:
            raise Refus("INVENTAIRE", f"fermeture.json illisible : {x!r}"[:160]) from None
        tires = {f.relative_to(t).as_posix(): f for f in t.rglob("*") if f.is_file()}
        dps = {r: sha(f.read_bytes()) for r, f in tires.items() if r.startswith("deps/")}
        autres = sorted(r for r in tires if not r.startswith("deps/") and r not in ("bom.json", "fermeture.json") and not r.startswith("maven-sommes/"))
        if autres or dps != decl:
            raise Refus("INVENTAIRE", f"non déclarés {sorted(set(dps) - set(decl))[:2]}, absents {sorted(set(decl) - set(dps))[:2]}, "
                                      f"empreinte différente {sorted(r for r in set(dps) & set(decl) if dps[r] != decl[r])[:2]}, hors deps/ {autres[:2]}")
        pr = {x["name"]: x["value"] for x in j.get("metadata", {}).get("properties", [])}
        return {"octets": len(o), "sha256": sha(o), "composants": len(j.get("components", [])), "complete": pr.get("supply-chain:fermeture-complete"),
                "refus": pr.get("supply-chain:refus"), "empreintes": f"{ok}/{tot} ({', '.join(sorted(algs)) or 'aucune'})", "couches": len(m["layers"]),
                "attestations": len(l), "inventaire": f"{len(dps)} fichiers sous deps/ déclarés", "tire": t}


def passage(k):
    b = Banc()
    try:
        _passage(b)
    finally:
        b.fin()


def dire(*champs):
    print("|".join(str(x) for x in champs), flush=True)


def _passage(b):
    v = lambda *a: subprocess.run(a, capture_output=True, text=True, env={"HOME": str(b.home), "PATH": "/usr/bin:/bin"}).stdout
    dire("OUTILS", f"cosign {v(b.o['cosign'], 'version').split('GitVersion:')[-1].split()[0]}", f"oras {v(b.o['oras'], 'version').split()[1]} sha256 {sha(pathlib.Path(b.o['oras']).read_bytes())[:16]}",
         f"zot {pathlib.Path(b.o['zot']).parent.name}", f"busybox sha256 {sha(pathlib.Path(BUSYBOX).read_bytes())[:16]}")
    dire("SUBSTITUTIONS", " ; ".join(b.substitutions()))
    pub = {}
    for nom, src, depot in ENTREES:
        c, s, d, m, ws = b.publier(nom, src, depot)
        t = [x["annotations"][TITRE] for x in m["layers"]] if m else []
        pub[nom] = (depot, d, src)
        dire("PUBLIÉE", nom, f"code {c}", d, f"{len(t)} couches", f"bom.json {'en couche' if 'bom.json' in t else 'ABSENT'}",
             f"types {sorted({x['mediaType'] for x in m['layers']}) if m else '-'}", t if len(t) <= 5 else f"{t[:5]}…", s[-300:])
    dire("REPRODUCTIBLE", "sample-app-3 et sample-app-4", "même digest" if pub["sample-app-3"][1] == pub["sample-app-4"][1] else "DIGESTS DIFFÉRENTS",
         pub["sample-app-3"][1], pub["sample-app-4"][1])
    # service tel quel : bom.json hors des couches (digest attendu : celui de T9, f1fa7a3e)
    c, s, ds, m, _ = b.publier("service", ENTREES[0][1], "builds/fermetures/sample-app-service", yaml_=SERVICE)
    dire("SERVICE", f"code {c}", ds, f"{len(m['layers'])} couches", [x["annotations"][TITRE] for x in m["layers"]], s[-200:])
    # oracle réel : f-1 (03, F2), les 7 fichiers que le service a publiés le 23/11 sous ce digest ; sortie sans bom.json
    reel = (F2 / "fermeture-1.digest").read_text().strip()
    for nom, y in (("service", SERVICE), ("variante", VARIANTE)):
        c, s, do, m, _ = b.publier(f"f-1-{nom}", F2 / "f-1", f"builds/fermetures/oracle-{nom}", yaml_=y)
        dire("ORACLE", f"f-1 par le script {nom}", f"code {c}", do, "= digest publié par le service" if do == reel else f"≠ digest publié {reel}",
             f"{len(m['layers']) if m else '-'} couches", s[-220:])
    for nom, (depot, d, _) in pub.items():
        b.signer(depot, d)
    b.signer("builds/fermetures/sample-app-service", ds)
    # positifs
    for nom, (depot, d, src) in pub.items():
        try:
            r = b.lire(depot, d)
        except Refus as x:
            dire("LU", nom, "REFUSÉ", x)
            continue
        o = (src / "bom.json").read_bytes()
        dire("LU", nom, "OK", f"{r['couches']} couches", f"SBOM {r['octets']} octets sha256 {r['sha256'][:16]}", "octets du passage" if sha(o) == r["sha256"] else "OCTETS DIFFÉRENTS DU PASSAGE",
             f"{r['composants']} composants", f"complète {r['complete']}", f"refus {r['refus']}", f"empreintes {r['empreintes']}", f"inventaire {r['inventaire']}", f"{r['attestations']} attestation(s)",
             "vue tirée = sortie de fermer.py" if arbre(r["tire"]) == arbre(src) else "VUE TIRÉE DIFFÉRENTE")
    # négatifs (une copie par cas, chacune dans son dépôt)
    src3 = ENTREES[0][1]
    d3 = pub["sample-app-3"][1]

    def cas(nom, depot, d, **kw):
        try:
            r = b.lire(depot, d, **kw)
            dire("NÉGATIF", nom, "ADMIS À TORT", r["sha256"][:16])
        except Refus as x:
            dire("NÉGATIF", nom, f"refusé {x.code}", str(x).split(" : ", 1)[1][:220])

    cas("service tel quel (bom.json hors des couches), signé", "builds/fermetures/sample-app-service", ds)

    def altere(f):
        p = f / "bom.json"
        p.write_bytes(p.read_bytes().replace(b'"sample-app"', b'"sample-apq"', 1))

    c, s, da, m, _ = b.publier("altere", src3, "builds/fermetures/n-altere", retouche=altere)
    dire("NÉGATIF-PRÉPARÉ", "SBOM changé après signature", f"nouveau digest {da}", "≠ signé" if da != d3 else "MÊME DIGEST")
    cas("SBOM changé, sans signature", "builds/fermetures/n-altere", da)
    for suf in ("sig", "att"):   # l'attaquant recopie la signature et l'attestation du digest signé
        man = b.zone.http("GET", f"/v2/builds/fermetures/sample-app/manifests/sha256-{d3[7:]}.{suf}")[2]
        mj = json.loads(man)
        for x in [mj["config"], *mj["layers"]]:
            b.zone.blob("builds/fermetures/n-altere", b.zone.http("GET", f"/v2/builds/fermetures/sample-app/blobs/{x['digest']}")[2])
        b.zone.http("PUT", f"/v2/builds/fermetures/n-altere/manifests/sha256-{da[7:]}.{suf}", man, b.z.MANIFESTE)
    cas("SBOM changé, .sig et .att du digest signé recopiés", "builds/fermetures/n-altere", da)

    c, s, dk, m, _ = b.publier("blob", src3, "builds/fermetures/n-blob")
    b.signer("builds/fermetures/n-blob", dk)
    bb = next(x for x in m["layers"] if x["annotations"][TITRE] == "bom.json")["digest"]
    f = b.zone.d / "zot/builds/fermetures/n-blob/blobs/sha256" / bb[7:]
    f.write_bytes(f.read_bytes().replace(b'"sample-app"', b'"sample-apq"', 1))
    cas("octets de bom.json changés dans le stockage de Zot (même digest)", "builds/fermetures/n-blob", dk)

    c, s, de, m, _ = b.publier("etrangere", src3, "builds/fermetures/n-etrangere")
    b.signer("builds/fermetures/n-etrangere", de, cle=b.etrangere)
    cas("signé par une clé étrangère", "builds/fermetures/n-etrangere", de)

    c, s, dn, m, _ = b.publier("sans-att", src3, "builds/fermetures/n-sans-att")
    b.signer("builds/fermetures/n-sans-att", dn, att=False)
    cas("signature sans attestation", "builds/fermetures/n-sans-att", dn)

    c, s, di, m, _ = b.publier("illisible", src3, "builds/fermetures/n-illisible")
    bon = b.zone.dsse(b.chains, b.enonce("builds/fermetures/n-illisible", di))
    b.signer("builds/fermetures/n-illisible", di, enveloppes=[bon, b.zone.dsse(b.chains, b"pas du json")])
    cas("attestation plus récente illisible (signée, charge non JSON)", "builds/fermetures/n-illisible", di)

    c, s, dj, m, _ = b.publier("sujet", src3, "builds/fermetures/n-sujet")
    b.signer("builds/fermetures/n-sujet", dj, enveloppes=[b.zone.dsse(b.chains, b.enonce("builds/fermetures/n-sujet", dj, sujet=pub["npm-cache"][1]))])
    cas("attestation d'un autre sujet", "builds/fermetures/n-sujet", dj)

    # attestations comptées : une seconde enveloppe que cosign ne rend pas (autre clé, autre type) doit faire refuser
    for nom, env in (("seconde attestation signée par une clé étrangère", lambda dep, d: b.zone.dsse(b.etrangere, b.enonce(dep, d))),
                     ("seconde attestation d'un autre type (SLSA v0.2), même clé", lambda dep, d: b.zone.dsse(b.chains, {**b.enonce(dep, d), "predicateType": "https://slsa.dev/provenance/v0.2"}))):
        dep = f"builds/fermetures/n-compte-{len(nom)}"
        c, s, dc, m, _ = b.publier("compte", src3, dep)
        b.signer(dep, dc, enveloppes=[b.zone.dsse(b.chains, b.enonce(dep, dc)), env(dep, dc)])
        cas(nom, dep, dc)

    def copie(dep, changer):
        """Manifeste de sample-app-3 recopié à la main dans dep, changé, poussé par digest, signé : rend son digest."""
        mj = json.loads(b.zone.http("GET", f"/v2/builds/fermetures/sample-app/manifests/{d3}")[2])
        for x in [mj["config"], *mj["layers"]]:
            b.zone.blob(dep, b.zone.http("GET", f"/v2/builds/fermetures/sample-app/blobs/{x['digest']}")[2])
        changer(mj, dep)
        dd = b.zone.manifeste(dep, mj)
        b.signer(dep, dd)
        return dd

    def double(mj, dep):
        mj["layers"].append({"mediaType": FICHIER, **b.zone.blob(dep, (src3 / "bom.json").read_bytes() + b"\n"), "annotations": {TITRE: "bom.json"}})

    cas("deux couches bom.json, signé", "builds/fermetures/n-double", copie("builds/fermetures/n-double", double))
    cas("autre artifactType, signé", "builds/fermetures/n-type", copie("builds/fermetures/n-type", lambda mj, dep: mj.update(artifactType="application/vnd.example.autre")))

    c, s, dz, m, _ = b.publier("couche", src3, "builds/fermetures/n-couche")
    b.signer("builds/fermetures/n-couche", dz)
    zz = next(x for x in m["layers"] if x["annotations"][TITRE].endswith(".zip"))["digest"]
    f = b.zone.d / "zot/builds/fermetures/n-couche/blobs/sha256" / zz[7:]
    g = bytearray(f.read_bytes())
    g[len(g) // 2] ^= 1
    f.write_bytes(bytes(g))
    cas("octets d'un .zip de deps/ changés dans le stockage de Zot (même digest)", "builds/fermetures/n-couche", dz)

    def retouche_bom(changer):
        def r(f):
            p = f / "bom.json"
            j = json.loads(p.read_text())
            p.write_text(json.dumps(changer(j), indent=1, ensure_ascii=False))
        return r

    for nom, dep, rt in (("bom.json vide ({}), signé", "builds/fermetures/n-forme", retouche_bom(lambda j: {})),
                         ("empreinte BLAKE3 ajoutée (algorithme que le lecteur ne sait pas calculer)", "builds/fermetures/n-algo",
                          retouche_bom(lambda j: {**j, "components": [{**c, "hashes": [*c["hashes"], {"alg": "BLAKE3", "content": "0" * 64}]} if c.get("hashes") else c
                                                                       for c in j["components"]]}))):
        c, s, dr, m, _ = b.publier(dep.rsplit("/", 1)[1], src3, dep, retouche=rt)
        b.signer(dep, dr)
        cas(nom, dep, dr)

    def ajout(f):
        p = f / "deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.4.zip"
        p.write_bytes(b"non declare")

    c, s, dw, m, _ = b.publier("ajout", src3, "builds/fermetures/n-ajout", retouche=ajout)
    b.signer("builds/fermetures/n-ajout", dw)
    cas("fichier non déclaré ajouté sous deps/, signé", "builds/fermetures/n-ajout", dw)

    def incoherent(f):
        p = f / "bom.json"
        j = json.loads(p.read_text())
        h = next(h for c in j["components"] for h in c.get("hashes", []))
        h["content"] = "0" * len(h["content"])
        p.write_text(json.dumps(j, indent=1, ensure_ascii=False))

    c, s, dx, m, _ = b.publier("incoherent", src3, "builds/fermetures/n-incoherent", retouche=incoherent)
    b.signer("builds/fermetures/n-incoherent", dx)
    cas("SBOM signé dont une empreinte n'est dans aucune couche", "builds/fermetures/n-incoherent", dx)

    # inventaire, branches ajoutées après la première passe (SB8) : le .mod n'a pas de purl, aucune empreinte du SBOM ne le couvre
    MOD = "deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.mod"

    def sans_mod(f):
        (f / MOD).unlink()

    def mod_change(f):
        (f / MOD).write_bytes((f / MOD).read_bytes() + b"// ajout\n")

    def racine(f):
        (f / "notes.txt").write_text("hors deps/\n")

    def fj_illisible(f):
        (f / "fermeture.json").write_text("pas du json")

    for nom, dep, rt in (("fichier déclaré retiré (le .mod), signé", "builds/fermetures/n-sans-mod", sans_mod),
                         ("fichier déclaré aux octets changés (le .mod), signé", "builds/fermetures/n-mod-change", mod_change),
                         ("fichier ajouté hors de deps/ (notes.txt), signé", "builds/fermetures/n-racine", racine),
                         ("fermeture.json illisible, signé", "builds/fermetures/n-fj", fj_illisible)):
        c, s, dr, m, _ = b.publier(dep.rsplit("/", 1)[1], src3, dep, retouche=rt)
        b.signer(dep, dr)
        cas(nom, dep, dr)

    c, s, dg, m, _ = b.publier("sans-fichiers", SANS_FICHIERS, "builds/fermetures/n-sans-fichiers")
    b.signer("builds/fermetures/n-sans-fichiers", dg)
    dire("NÉGATIF-PRÉPARÉ", "fermeture sans ses fichiers (java-gradle, deps/ effacé par partie_b_fermer.py)", f"code {c}", f"{len(m['layers'])} couches",
         [x["annotations"][TITRE] for x in m["layers"]])
    cas("fermeture signée sans ses fichiers, SBOM qui les déclare", "builds/fermetures/n-sans-fichiers", dg)


def occupe(d):
    """Octets réellement occupés sous d (blocs alloués), liens compris."""
    return sum(os.lstat(os.path.join(p, f)).st_blocks * 512 for p, _, fs in os.walk(d) for f in fs)


def depot_tout(rel):
    s = unicodedata.normalize("NFKD", rel).encode("ascii", "ignore").decode().lower()
    return "builds/fermetures/tout/" + re.sub(r"[^a-z0-9]+", "-", s).strip("-")


def tout(k):
    """Chaque fermeture dans un banc neuf : publiée par la variante, signée par la clé jetable, lue par lire(). Le banc précédent
    (Zot, clés, copies, vue tirée) est effacé avant le suivant ; le pic de disque est mesuré juste après la lecture."""
    fermetures = sorted(f.parent for f in TOUT.rglob("fermeture.json"))
    recent = max(os.lstat(os.path.join(p, f)).st_mtime for d in fermetures for p, _, fs in os.walk(d) for f in fs)
    import datetime
    dire("POPULATION", f"{len(fermetures)} fermetures sous {TOUT}", "fichier le plus récent " +
         datetime.datetime.fromtimestamp(recent, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
    cas = []
    for src in fermetures:
        rel = src.relative_to(TOUT).as_posix()
        cas.append((rel, src, None, set()))
        extra = {p.name for p in src.iterdir()} - {"bom.json", "fermeture.json", "deps", "maven-sommes"}
        if extra and extra <= DU_BANC:
            cas.append((f"{rel} sans {','.join(sorted(extra))} (fichier du banc)", src, lambda f, e=extra: [(f / n).unlink() for n in e], extra))
    pic, bilan = 0, {}
    for i, (nom, src, rt, retire) in enumerate(cas):
        b = Banc()
        try:
            if i == 0:
                v = lambda *a: subprocess.run(a, capture_output=True, text=True, env={"HOME": str(b.home), "PATH": "/usr/bin:/bin"}).stdout
                dire("OUTILS", f"cosign {v(b.o['cosign'], 'version').split('GitVersion:')[-1].split()[0]}", f"oras {v(b.o['oras'], 'version').split()[1]} sha256 {sha(pathlib.Path(b.o['oras']).read_bytes())[:16]}",
                     f"zot {pathlib.Path(b.o['zot']).parent.name}", f"busybox sha256 {sha(pathlib.Path(BUSYBOX).read_bytes())[:16]}")
            depot = depot_tout(nom)
            c, s, d, m, _ = b.publier("f", src, depot, retouche=rt)
            if c:
                dire("LU", nom, "PUBLICATION KO", f"code {c}", s[-300:])
                bilan["publication KO"] = bilan.get("publication KO", 0) + 1
                continue
            b.signer(depot, d)
            try:
                r = b.lire(depot, d)
            except Refus as x:
                o = occupe(b.run)
                pic = max(pic, o)
                dire("LU", nom, "REFUSÉ", d, f"{len(m['layers'])} couches", x, f"disque {o // 2**20} Mio")
                bilan[f"refusé {x.code}"] = bilan.get(f"refusé {x.code}", 0) + 1
                continue
            o = occupe(b.run)
            pic = max(pic, o)
            ref = {p: h for p, h in arbre(src).items() if p not in retire}
            dire("LU", nom, "OK", d, f"{r['couches']} couches", f"SBOM {r['octets']} octets sha256 {r['sha256'][:16]}",
                 "octets du passage" if sha((src / "bom.json").read_bytes()) == r["sha256"] else "OCTETS DIFFÉRENTS DU PASSAGE",
                 f"{r['composants']} composants", f"complète {r['complete']}", f"refus {r['refus']}", f"empreintes {r['empreintes']}", f"inventaire {r['inventaire']}",
                 f"{r['attestations']} attestation(s)", ("vue tirée = sortie de fermer.py" + (f" moins {','.join(sorted(retire))}" if retire else "")) if arbre(r["tire"]) == ref else "VUE TIRÉE DIFFÉRENTE",
                 f"disque {o // 2**20} Mio")
            bilan["OK"] = bilan.get("OK", 0) + 1
        finally:
            b.fin()
            b.z.lance("umount", "/etc/hosts")   # la zone monte /etc/hosts depuis son dossier, que le banc suivant efface
    # quatre enveloppes : les énoncés réels de Chains de 74c265e7 (2 de TaskRun, 2 de PipelineRun), re-signés tels quels par la clé jetable
    b = Banc()
    try:
        pl = [base64.b64decode(json.loads(l)["payload"]) for l in REELLE.read_text().splitlines() if l.strip()]
        reel = (F2 / "fermeture-1.digest").read_text().strip()
        c, s, do, m, _ = b.publier("f-1", F2 / "f-1", "builds/fermetures/oracle-variante")
        b.signer("builds/fermetures/oracle-variante", do, enveloppes=[b.zone.dsse(b.chains, p) for p in pl])
        sujets = sorted({x["digest"]["sha256"][:16] for p in pl for x in json.loads(p)["subject"]})
        try:
            r = b.lire("builds/fermetures/oracle-variante", do)
            dire("QUATRE", "f-1, énoncés réels", "ADMIS", r["attestations"])
        except Refus as x:
            dire("QUATRE", "f-1, énoncés réels", f"{len(pl)} énoncés, sujets {sujets}", do, "= digest publié par le service" if do == reel else f"≠ {reel}", "refusé", x)
        # mêmes énoncés, sujet remplacé par la fermeture de sample-app (passage 3 de la tâche) : lecture complète à 4 attestations
        src3 = ENTREES[0][1]
        c, s, d3, m, _ = b.publier("sample-app-3", src3, "builds/fermetures/quatre")
        env = []
        for p in pl:
            e = json.loads(p)
            e["subject"] = [{"name": f"{b.z.REG}/builds/fermetures/quatre", "digest": {"sha256": d3[7:]}}]
            env.append(b.zone.dsse(b.chains, json.dumps(e).encode()))
        b.signer("builds/fermetures/quatre", d3, enveloppes=env)
        try:
            r = b.lire("builds/fermetures/quatre", d3)
            dire("QUATRE", "sample-app-3, sujet remplacé", "OK", d3, f"{r['attestations']} attestation(s)", f"SBOM sha256 {r['sha256'][:16]}", f"empreintes {r['empreintes']}", f"inventaire {r['inventaire']}")
        except Refus as x:
            dire("QUATRE", "sample-app-3, sujet remplacé", "REFUSÉ", d3, x)
    finally:
        b.fin()
        b.z.lance("umount", "/etc/hosts")
    dire("BILAN", f"{len(cas)} cas", " ; ".join(f"{k} {v}" for k, v in sorted(bilan.items())), f"pic de disque {pic // 2**20} Mio")
    shutil.rmtree(C / "run", ignore_errors=True)


# --- répétition du second pod d'essai (publier-fermeture, tache.py pod_publier) contre le Zot jetable ---

POD2 = A / "tache/pod2"
SORTIE_POD = A / "tache/passage-forgejo-2/v/sortie/fermeture"   # même arbre que le PVC du premier pod (bd1ff52e) : tache.sh passage_forgejo 2
BUSYBOX_IMAGE = "6203589853db19ddb3ee95feaa707b73e1037d022379765a6ca973fc341b4672"   # /busybox/busybox de c7bebae2 (pod-releve-publier-1)
ORAS_IMAGE = "2be7e2b668fc32329408ca17f104021bdb93407266537b6410668ed7d05c4611"      # /usr/local/bin/oras de c7bebae2 (idem)


def busybox_image(dest):
    """Busybox de l'image c7bebae2 et noms de ses applets (liens /busybox/* vers /busybox/busybox), tirés du layout local écrit par
    pod.sh releve_publier ; empreinte contrôlée."""
    import tarfile
    lay = POD2 / "image-etape/l"
    m = json.loads((lay / "blobs/sha256" / json.loads((lay / "index.json").read_text())["manifests"][0]["digest"][7:]).read_text())
    applets, binaire = [], None
    for c in m["layers"]:
        with tarfile.open(lay / "blobs/sha256" / c["digest"][7:]) as t:
            for i in t.getmembers():
                n = i.name.removeprefix("./")
                if n == "busybox/busybox" and i.isfile():
                    binaire = t.extractfile(i).read()
                elif n.startswith("busybox/") and i.issym() and i.linkname == "/busybox/busybox":
                    applets.append(n.split("/", 1)[1])
    assert binaire and sha(binaire) == BUSYBOX_IMAGE, "busybox de l'image : empreinte"
    dest.write_bytes(binaire)
    dest.chmod(0o755)
    return sorted(applets)


def repetition_pod2(k):
    """Les conteneurs du second pod rendu, rejoués contre le Zot jetable : script et bilan décodés de l'env de placer (les octets que
    le pod placera), busybox de l'image avec les applets de son /busybox, oras de mise (même binaire que l'image), fermeture de
    tache.sh passage_forgejo 2 montée en lecture seule. Chemins fixes du pod remplacés (liste imprimée). config.json jetable, sans
    authentification : le compte poc-fermetures et sa condition CEL ne sont pas rejoués (mesurés par la brique 03, f2-compte)."""
    pd = json.loads((POD2 / "pod.json").read_text())
    pl, pas_ = pd["spec"]["initContainers"][0], pd["spec"]["containers"][0]
    ev = {e["name"]: e["value"] for e in pl["env"]}
    script, bilan = base64.b64decode(ev["SCRIPT"]).decode(), base64.b64decode(ev["BILAN"]).decode()
    depot = next(e["value"] for e in pas_["env"] if e["name"] == "DEPOT")
    nom = depot.split("/", 1)[1]
    print(f"pod rendu : sha256 {sha((POD2 / 'pod.json').read_bytes())[:16]} ; script placé {sha(script.encode())[:16]} ; bilan.sh {sha(bilan.encode())[:16]} ; DEPOT {depot}")
    b = Banc()
    try:
        assert sha(pathlib.Path(b.o["oras"]).read_bytes()) == ORAS_IMAGE, "oras de mise : pas celui de l'image"
        bb = b.run / "busybox"
        applets = busybox_image(bb)
        bin_ = b.run / "bin-image"
        bin_.mkdir()
        for a in applets:
            (bin_ / a).symlink_to(bb)
        (bin_ / "oras").symlink_to(b.o["oras"])
        print(f"busybox de l'image : {BUSYBOX_IMAGE[:16]}, {len(applets)} applets ; oras {ORAS_IMAGE[:16]} ; PATH : ces liens seuls")
        ws = b.run / "pod2"
        sortie = ws / "workspace-sortie"
        shutil.copytree(SORTIE_POD, sortie / "fermeture")
        b.z.lance("mount", "--bind", str(sortie), str(sortie))
        b.z.lance("mount", "-o", "remount,bind,ro", str(sortie))
        for d in ("results", "layout", "scripts", "etc-zot", "sans-cgroup"):
            (ws / d).mkdir()
        (ws / "etc-zot/config.json").write_text('{"auths": {}}')
        table = {"/workspace/sortie": str(sortie), "/tekton/results": str(ws / "results"), "/etc/ca-poc/ca.crt": str(b.zone.ca),
                 "/etc/zot": str(ws / "etc-zot"), "/layout": str(ws / "layout"), "HOME=/tmp": f"HOME={b.home}", "/sys/fs/cgroup/": str(ws / "sans-cgroup") + "/"}
        motif = re.compile("|".join(re.escape(x) for x in sorted(table, key=len, reverse=True)))
        vus = set()

        def remplacer(t):
            return motif.sub(lambda m: vus.add(m.group(0)) or table[m.group(0)], t)
        (ws / "scripts/script-0").write_text(remplacer(script))
        (ws / "scripts/bilan.sh").write_text(remplacer(bilan))
        assert vus == set(table), f"chemins absents des textes : {set(table) - vus}"
        lt = {"/busybox/sh": f"{bb} sh", "/tekton/scripts/script-0": f"{bb} sh {ws}/scripts/script-0", "/tekton/scripts/bilan.sh": f"{ws}/scripts/bilan.sh"}
        lancer = re.sub("|".join(re.escape(x) for x in sorted(lt, key=len, reverse=True)), lambda m: lt[m.group(0)], pas_["command"][2])
        print(f"substitutions (passe unique) : {', '.join(sorted(table))} ; commande : /busybox/sh, /tekton/scripts/script-0 (lancé par sh, pas par son #!), /tekton/scripts/bilan.sh")
        p = subprocess.run([str(bb), "sh", "-c", lancer], capture_output=True, text=True, timeout=900, cwd=ws, env={"PATH": str(bin_), "DEPOT": depot})
        print(f"## pas : code {p.returncode}")
        for l in (p.stdout + p.stderr).strip().splitlines():
            print("  |", l.replace(str(ws), "<ws>").replace(str(b.run), "<banc>"))
        d = (ws / "results/IMAGE_DIGEST").read_text() if (ws / "results/IMAGE_DIGEST").exists() else None
        if not d:
            dire("BILAN", f"répétition pod2 {k}", f"code {p.returncode}", "aucun digest")
            return
        brut = b.zone.http("GET", f"/v2/{nom}/manifests/{d}")[2]
        m = json.loads(brut)
        print(f"manifeste relu du Zot jetable : sha256:{sha(brut)} ({'= IMAGE_DIGEST' if 'sha256:' + sha(brut) == d else 'DIFFÉRENT'}) ; artifactType {m.get('artifactType')} ; "
              f"annotations {m.get('annotations')} ; config {m['config']['mediaType']} {m['config']['size']} o")
        f = {x.relative_to(sortie / "fermeture").as_posix(): sha(x.read_bytes()) for x in sorted((sortie / "fermeture").rglob("*")) if x.is_file()}
        for c in m["layers"]:
            t = c.get("annotations", {}).get(TITRE)
            print(f"  couche {t} {c['digest']} {c['size']} o {c['mediaType']} : {'= fichier' if f.get(t) == c['digest'][7:] else 'DIFFÉRENTE du fichier'}")
        tags = json.loads(b.zone.http("GET", f"/v2/{nom}/tags/list")[2]).get("tags")
        titres = [c.get("annotations", {}).get(TITRE) for c in m["layers"]]
        dire("BILAN", f"répétition pod2 {k}", f"code {p.returncode}", d, f"{len(m['layers'])} couches", f"bom.json en couche {'oui' if 'bom.json' in titres else 'NON'}",
             f"couches = fichiers {sorted(titres) == sorted(f)}", f"tags du dépôt {tags}")
    finally:
        b.fin()


if __name__ == "__main__":
    if sys.argv[1:2] == ["rendre"]:
        rendre()
    elif sys.argv[1:2] == ["pod2"] and len(sys.argv) == 3:
        repetition_pod2(int(sys.argv[2]))
    elif sys.argv[1:2] == ["passage"] and len(sys.argv) == 3:
        passage(int(sys.argv[2]))
    elif sys.argv[1:2] == ["tout"] and len(sys.argv) == 3:
        tout(int(sys.argv[2]))
    else:
        raise SystemExit(__doc__)
