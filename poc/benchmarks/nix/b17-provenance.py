"""Jalon B17 (27/11/2026) : provenance SLSA v1 (énoncé in-toto v1) écrite par le passage qui a construit (b17.sh).

  b17-provenance.py <faits.json> <sortie.json>

faits.json est écrit par b17.sh pendant le passage : store, racine, attributs et sorties (attribut → chemin), dérivations,
commit et dossier du flake, blob git du script, options réellement passées à nix build, heures mesurées, identifiant
d'invocation, version de Nix, métadonnées du flake (nix flake metadata --json), nom de la clé du cache.
Tout le reste est lu dans le store pendant l'appel : fermeture des dérivations (sources à sortie fixe, URL et empreinte),
chemins substitués (signés par la clé du cache), sha256 des fichiers sujets. Aucune valeur de provenance n'est écrite ici,
hormis buildType et builder.id (URN du PoC). À lancer par python3 -I.
"""
import base64
import hashlib
import json
import os
import subprocess
import sys

BUILD_TYPE = "urn:supply-chain-poc:nix-flake-build:v1"
BUILDER_ID = "urn:supply-chain-poc:builder:poste-local:b17.sh"


def nix_json(*args):
    r = subprocess.run(["nix", *args], capture_output=True, text=True, check=True)
    return json.loads(r.stdout)


def sri_hex(sri):
    algo, _, b64 = sri.partition("-")
    return algo, base64.b64decode(b64).hex()


def sha256_fichier(chemin):
    h = hashlib.sha256()
    with open(chemin, "rb") as f:
        for bloc in iter(lambda: f.read(1 << 20), b""):
            h.update(bloc)
    return h.hexdigest()


def urls_fod(d):
    sa = d.get("structuredAttrs") or {}
    env = d.get("env") or {}
    for src in (sa, env):
        u = src.get("urls")
        if isinstance(u, list) and u:
            return u
        if isinstance(u, str) and u.strip():
            return u.split()
        if src.get("url"):
            return [src["url"]]
    return []


def rev_fod(d):
    sa = d.get("structuredAttrs") or {}
    env = d.get("env") or {}
    return sa.get("rev") or env.get("rev") or ""


def main(faits_f, sortie):
    F = json.load(open(faits_f))
    store, racine = F["store"], F["racine"]
    # 1. fermeture des dérivations des sorties demandées
    drvs = nix_json("derivation", "show", "--store", store, "-r", *F["derivations"])
    drvs = drvs.get("derivations", drvs)
    sources, sans_url = [], []
    for chemin, d in sorted(drvs.items()):
        outs = d.get("outputs", {})
        o = outs.get("out", {})
        if not o.get("hash"):
            continue   # pas une FOD
        nom = d.get("name") or chemin
        h = o["hash"]
        if not h.startswith(("sha256-", "sha512-", "sha1-")):
            algo = (o.get("hashAlgo") or "sha256").replace("r:", "")
            h = algo + "-" + base64.b64encode(bytes.fromhex(h)).decode()
        algo, hexa = sri_hex(h)
        mode = o.get("method") or ("nar" if str(o.get("hashAlgo", "")).startswith("r:") else "flat")
        u = urls_fod(d)
        rd = {"name": nom, "digest": {(algo if mode == "flat" else "nixNar" + algo.capitalize()): hexa},
              "annotations": {"nixDerivation": chemin if chemin.startswith("/") else "/nix/store/" + chemin,
                              "nixHashMode": mode, "nixHash": h}}
        if u:
            rd["uri"] = u[0]
            if len(u) > 1:
                rd["annotations"]["mirrors"] = u[1:]
        else:
            sans_url.append(nom)
            rd["annotations"]["note"] = "aucune URL lisible dans la dérivation"
        if rev_fod(d):
            rd["annotations"]["rev"] = rev_fod(d)
        sources.append(rd)
    # 2. chemins valides du store : substitués (signés par la clé du cache) ou construits ici
    info = nix_json("path-info", "--store", store, "--all", "--json", "--json-format", "1")
    info = info if isinstance(info, dict) else {x["path"]: x for x in info}
    cle = F["cleCache"] + ":"
    substitues = sorted(p for p, v in info.items() if not p.endswith(".drv") and any(s.startswith(cle) for s in (v.get("signatures") or [])))
    construits = [p for p, v in info.items() if not p.endswith(".drv") and v.get("ultimate")]
    deps_subst = [{"name": p[44:], "uri": "nix:" + p, "digest": {"nixNarSha256": sri_hex(info[p]["narHash"])[1]},
                   "annotations": {"nixSubstitutedFrom": F["substitut"], "nixSignedBy": F["cleCache"]}} for p in substitues]
    # 3. sujets
    sujets = []
    for attr, p in F["sorties"].items():
        nh = info[p]["narHash"]
        reel = racine + p
        if os.path.isfile(reel):
            sujets.append({"name": p[11:], "digest": {"sha256": sha256_fichier(reel)},
                           "annotations": {"nixAttribute": attr, "nixStorePath": p, "nixNarHash": nh}})
        else:
            b = os.path.join(reel, "bin")
            fichiers = sorted(os.listdir(b)) if os.path.isdir(b) else []
            for x in fichiers:
                sujets.append({"name": p[11:] + "/bin/" + x, "digest": {"sha256": sha256_fichier(os.path.join(b, x))},
                               "annotations": {"nixAttribute": attr, "nixStorePath": p, "nixNarHash": nh}})
            if not fichiers:
                sujets.append({"name": p[11:], "digest": {"nixNarSha256": sri_hex(nh)[1]},
                               "annotations": {"nixAttribute": attr, "nixStorePath": p, "nixNarHash": nh,
                                               "note": "dossier sans bin/ : empreinte NAR, pas sha256 d'un fichier"}})
            # B38 : disposition OCI (oci-layout et index.json) : chaque manifeste est un sujet, son digest est celui que le
            # cluster tire ; le fichier du blob est relu et doit avoir ce sha256.
            if os.path.isfile(os.path.join(reel, "oci-layout")) and os.path.isfile(os.path.join(reel, "index.json")):
                with open(os.path.join(reel, "index.json")) as f:
                    for m in json.load(f)["manifests"]:
                        h = m["digest"].split(":", 1)[1]
                        assert m["digest"].startswith("sha256:") and sha256_fichier(os.path.join(reel, "blobs", "sha256", h)) == h
                        sujets.append({"name": p[11:] + "/blobs/sha256/" + h, "digest": {"sha256": h},
                                       "annotations": {"nixAttribute": attr, "nixStorePath": p, "nixNarHash": nh,
                                                       "ociMediaType": m["mediaType"],
                                                       "ociRefName": m.get("annotations", {}).get("org.opencontainers.image.ref.name", ""),
                                                       "note": "manifeste OCI : digest de l'image poussée par digest"}})
    # 4. entrées du verrou
    verrou = []
    meta = F["flakeMetadata"]
    for nom, n in sorted(meta.get("locks", {}).get("nodes", {}).items()):
        lk = n.get("locked")
        if not lk:
            continue
        orig = n.get("original", {})
        rd = {"name": "flake-input:" + nom, "uri": orig.get("url") or "%s:%s" % (lk.get("type"), lk.get("url", "")),
              "digest": {}, "annotations": {"nixNarHash": lk.get("narHash", "")}}
        if lk.get("rev"):
            rd["digest"]["gitCommit"] = lk["rev"]
        if lk.get("narHash"):
            rd["digest"]["nixNarSha256"] = sri_hex(lk["narHash"])[1]
        verrou.append(rd)
    enonce = {
        "_type": "https://in-toto.io/Statement/v1",
        "subject": sujets,
        "predicateType": "https://slsa.dev/provenance/v1",
        "predicate": {
            "buildDefinition": {
                "buildType": BUILD_TYPE,
                "externalParameters": {"source": {"gitCommit": F["rev"], "dir": F["dir"], "flakeRef": F["flakeRefSansChemin"]},
                                       "attributes": list(F["sorties"].keys())},
                "internalParameters": {"nixBuildOptions": F["options"], "nixVersion": F["nixVersion"]},
                "resolvedDependencies": verrou + sources + deps_subst,
            },
            "runDetails": {
                "builder": {"id": BUILDER_ID, "version": {"nix": F["nixVersion"], "b17.sh": F["scriptBlob"]}},
                "metadata": {"invocationId": F["invocation"], "startedOn": F["debut"], "finishedOn": F["fin"]},
            },
        },
    }
    with open(sortie, "w") as f:
        json.dump(enonce, f, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    print("provenance : %d sujet(s) ; dépendances %d (verrou %d, sources FOD %d dont %d sans URL, substitués %d) ; construits ici %d"
          % (len(sujets), len(verrou) + len(sources) + len(deps_subst), len(verrou), len(sources), len(sans_url), len(deps_subst), len(construits)))
    for n in sans_url[:20]:
        print("  source sans URL : " + n)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
