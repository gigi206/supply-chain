"""Banc B11 (26/11/2026) : signe les narinfo d'un cache file:// par Transit d'OpenBao, hors de Nix (schéma de B9).

  signer   <cache> <nom> <url> <ca> <fichier jeton> <unitaire|lot> <taille lot> <liste> <ecrire|lire>
           empreinte « 1;chemin;NarHash;NarSize;références » de chaque narinfo, signée par POST <url>/v1/nix-transit/sign/cache
           (input, ou batch_input par lots) ; « vault:v1: » retiré, 64 octets contrôlés ; liste « fichier signature » écrite
           dans <liste> ; avec « ecrire », ligne « Sig: <nom>:<base64> » ajoutée au narinfo.
  verifier <cache> <clé publique nom:base64> <dossier de travail>
           vérifie par OpenSSL (Ed25519) chaque signature <nom> du cache sur l'empreinte recalculée, puis un témoin altéré
           (NarSize + 1) du premier narinfo.
  empreintes <cache>
           une empreinte par ligne, dans l'ordre des narinfo.

Le jeton est lu dans un fichier, jamais pris en argument ni affiché. À lancer par python3 -I.
Ajout B13 : avec B11_CONNECT=<ip>:<port> et B11_TLS_NAME=<nom>, la connexion va à <ip>:<port> (redirection kubectl
port-forward) en vérifiant le certificat pour <nom> ; <url> ne sert alors qu'au chemin.
"""
import base64
import http.client
import json
import os
import socket
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.request


def champs(chemin):
    d = {}
    with open(chemin) as f:
        for ligne in f:
            k, _, v = ligne.rstrip("\n").partition(": ")
            d.setdefault(k, v)
    return d


def empreinte(c, narsize=None):
    refs = ",".join("/nix/store/" + r for r in sorted(c.get("References", "").split()))
    return "1;%s;%s;%s;%s" % (c["StorePath"], c["NarHash"], narsize if narsize is not None else c["NarSize"], refs)


def narinfos(cache):
    return sorted(f for f in os.listdir(cache) if f.endswith(".narinfo"))


def signer(cache, nom, url, ca, jeton, mode, lot, liste, ecrire):
    with open(jeton) as f:
        tok = f.read().strip()
    ctx = ssl.create_default_context(cafile=ca)

    connect, nom_tls = os.environ.get("B11_CONNECT"), os.environ.get("B11_TLS_NAME")

    def post(corps):
        if connect:
            hote, port = connect.rsplit(":", 1)

            class C(http.client.HTTPSConnection):
                def connect(self):
                    self.sock = ctx.wrap_socket(socket.create_connection((hote, int(port))), server_hostname=nom_tls)
            c = C(nom_tls, int(port), context=ctx)
            c.request("POST", "/v1/nix-transit/sign/cache", body=json.dumps(corps),
                      headers={"X-Vault-Token": tok, "Content-Type": "application/json"})
            rep = c.getresponse(); donnees = rep.read()
            if rep.status != 200:
                raise SystemExit("ERREUR HTTP %d : %s" % (rep.status, donnees.decode()[:300]))
            return json.loads(donnees)
        req = urllib.request.Request(url + "/v1/nix-transit/sign/cache", data=json.dumps(corps).encode(), method="POST",
                                     headers={"X-Vault-Token": tok, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, context=ctx) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            raise SystemExit("ERREUR HTTP %d : %s" % (e.code, e.read().decode()[:300]))

    fichiers = narinfos(cache)
    emps = [empreinte(champs(os.path.join(cache, f))) for f in fichiers]
    b64 = [base64.b64encode(e.encode()).decode() for e in emps]
    t0 = time.time()
    sigs, requetes = [], 0
    if mode == "unitaire":
        for x in b64:
            sigs.append(post({"input": x})["data"]["signature"]); requetes += 1
    else:
        n = int(lot)
        for i in range(0, len(b64), n):
            r = post({"batch_input": [{"input": x} for x in b64[i:i + n]]}); requetes += 1
            for res in r["data"]["batch_results"]:
                if res.get("error"):
                    raise SystemExit("ERREUR de lot : " + res["error"])
                sigs.append(res["signature"])
    duree = time.time() - t0
    if len(sigs) != len(fichiers):
        raise SystemExit("ERREUR : %d signatures pour %d narinfo" % (len(sigs), len(fichiers)))
    prefixes = {s.split(":")[0] + ":" + s.split(":")[1] for s in sigs}
    brutes = [s.split(":", 2)[2] for s in sigs]
    tailles = {len(base64.b64decode(s)) for s in brutes}
    with open(liste, "w") as f:
        for fic, s in zip(fichiers, brutes):
            f.write("%s %s\n" % (fic, s))
    if ecrire == "ecrire":
        for fic, s in zip(fichiers, brutes):
            with open(os.path.join(cache, fic), "a") as f:
                f.write("Sig: %s:%s\n" % (nom, s))
    print("signer %s : %d narinfo, %d requête(s), %.1f s ; préfixes %s ; tailles décodées %s octets%s"
          % (mode, len(fichiers), requetes, duree, sorted(prefixes), sorted(tailles), " ; Sig ajoutées" if ecrire == "ecrire" else ""))


def verifier(cache, pub, travail):
    nom, _, cle = pub.partition(":")
    brut = base64.b64decode(cle)
    os.makedirs(travail, exist_ok=True)
    der = os.path.join(travail, "pub.der")
    with open(der, "wb") as f:
        f.write(bytes.fromhex("302a300506032b6570032100") + brut)   # SubjectPublicKeyInfo Ed25519

    def ok(msg, sig):
        with open(os.path.join(travail, "msg"), "wb") as f:
            f.write(msg.encode())
        with open(os.path.join(travail, "sig"), "wb") as f:
            f.write(sig)
        r = subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-keyform", "DER", "-inkey", der, "-rawin",
                            "-in", os.path.join(travail, "msg"), "-sigfile", os.path.join(travail, "sig")],
                           capture_output=True, text=True)
        return r.returncode == 0

    bons = mauvais = 0
    premier = None
    for fic in narinfos(cache):
        c = champs(os.path.join(cache, fic))
        s = [l.split(":", 2)[2] for l in open(os.path.join(cache, fic)).read().splitlines() if l.startswith("Sig: %s:" % nom)]
        if len(s) != 1:
            print("  %s : %d signature(s) %s" % (fic, len(s), nom)); mauvais += 1; continue
        sig = base64.b64decode(s[0])
        if ok(empreinte(c), sig):
            bons += 1
            premier = premier or (c, sig, fic)
        else:
            mauvais += 1; print("  %s : signature REFUSÉE par OpenSSL" % fic)
    print("verifier OpenSSL : clé %s de %d octets ; %d signature(s) vérifiée(s), %d en échec" % (nom, len(brut), bons, mauvais))
    if premier:
        c, sig, fic = premier
        alt = ok(empreinte(c, narsize=int(c["NarSize"]) + 1), sig)
        print("témoin altéré (%s, NarSize + 1) : %s" % (fic, "ACCEPTÉ (anomalie)" if alt else "refusé"))


if __name__ == "__main__":
    if sys.argv[1] == "signer" and len(sys.argv) == 11:
        signer(*sys.argv[2:11])
    elif sys.argv[1] == "empreintes" and len(sys.argv) == 3:
        for fic in narinfos(sys.argv[2]):
            print(empreinte(champs(os.path.join(sys.argv[2], fic))))
    elif sys.argv[1] == "verifier" and len(sys.argv) == 5:
        verifier(*sys.argv[2:5])
    else:
        raise SystemExit(__doc__)
