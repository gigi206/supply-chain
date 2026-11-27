"""Jalon B16 (27/11/2026) : enveloppe DSSE d'une provenance in-toto, signée par Transit d'OpenBao (clé nix-transit/keys/attestation).

  signer   <énoncé.json> <url> <ca> <fichier jeton> <keyid> <enveloppe de sortie>
           PAE DSSEv1 de l'énoncé (payloadType application/vnd.in-toto+json), signé par POST <url>/v1/nix-transit/sign/attestation
           (input = base64 du PAE) ; « vault:v1: » retiré, 64 octets contrôlés ; enveloppe {payloadType, payload, signatures}.
  verifier <enveloppe> <clé publique nom:base64> <dossier de travail> [<fichier sujet>…]
           vérifie la signature du PAE par OpenSSL (Ed25519), puis un témoin altéré (un octet du payload changé) ; avec des
           fichiers, contrôle que chaque fichier a son sha256 parmi les sujets de l'énoncé.
  pae      <énoncé.json>
           base64 du PAE, sur une ligne (pour le comparer à l'entrée gardée en clair par l'audit).

Le jeton est lu dans un fichier, jamais pris en argument ni affiché. À lancer par python3 -I.
Avec B11_CONNECT=<ip>:<port> et B11_TLS_NAME=<nom> (comme b11-signer.py), la connexion va à <ip>:<port> en vérifiant le
certificat pour <nom> ; <url> ne sert alors qu'au chemin.
"""
import base64
import hashlib
import http.client
import json
import os
import socket
import ssl
import subprocess
import sys
import urllib.error
import urllib.request

TYPE = "application/vnd.in-toto+json"
CHEMIN = "/v1/nix-transit/sign/attestation"


def pae(payload_type, payload):
    t = payload_type.encode()
    return b"DSSEv1 %d %s %d %s" % (len(t), t, len(payload), payload)


def lire_enonce(chemin):
    with open(chemin, "rb") as f:
        brut = f.read()
    json.loads(brut)   # doit être un JSON valide ; signé tel quel, octet pour octet
    return brut


def signer(enonce, url, ca, jeton, keyid, sortie):
    with open(jeton) as f:
        tok = f.read().strip()
    ctx = ssl.create_default_context(cafile=ca)
    connect, nom_tls = os.environ.get("B11_CONNECT"), os.environ.get("B11_TLS_NAME")
    payload = lire_enonce(enonce)
    m = pae(TYPE, payload)
    corps = json.dumps({"input": base64.b64encode(m).decode()})
    entetes = {"X-Vault-Token": tok, "Content-Type": "application/json"}
    if connect:
        hote, port = connect.rsplit(":", 1)

        class C(http.client.HTTPSConnection):
            def connect(self):
                self.sock = ctx.wrap_socket(socket.create_connection((hote, int(port))), server_hostname=nom_tls)
        c = C(nom_tls, int(port), context=ctx)
        c.request("POST", CHEMIN, body=corps, headers=entetes)
        rep = c.getresponse(); donnees = rep.read()
        if rep.status != 200:
            raise SystemExit("ERREUR HTTP %d : %s" % (rep.status, donnees.decode()[:300]))
        r = json.loads(donnees)
    else:
        req = urllib.request.Request(url + CHEMIN, data=corps.encode(), method="POST", headers=entetes)
        try:
            with urllib.request.urlopen(req, context=ctx) as h:
                r = json.load(h)
        except urllib.error.HTTPError as e:
            raise SystemExit("ERREUR HTTP %d : %s" % (e.code, e.read().decode()[:300]))
    s = r["data"]["signature"]
    prefixe, brute = s.rsplit(":", 1)
    n = len(base64.b64decode(brute))
    if n != 64:
        raise SystemExit("ERREUR : signature de %d octets" % n)
    env = {"payloadType": TYPE, "payload": base64.b64encode(payload).decode(),
           "signatures": [{"keyid": keyid, "sig": brute}]}
    with open(sortie, "w") as f:
        json.dump(env, f, indent=2); f.write("\n")
    print("signer DSSE : énoncé %d octets (sha256 %s…) ; PAE sha256 %s… ; préfixe %s ; signature %d octets ; keyid %s"
          % (len(payload), hashlib.sha256(payload).hexdigest()[:16], hashlib.sha256(m).hexdigest()[:16], prefixe, n, keyid))


def verifier(enveloppe, pub, travail, fichiers):
    nom, _, cle = pub.partition(":")
    brut = base64.b64decode(cle)
    os.makedirs(travail, exist_ok=True)
    der = os.path.join(travail, "pub.der")
    with open(der, "wb") as f:
        f.write(bytes.fromhex("302a300506032b6570032100") + brut)   # SubjectPublicKeyInfo Ed25519

    def ok(msg, sig):
        with open(os.path.join(travail, "msg"), "wb") as f:
            f.write(msg)
        with open(os.path.join(travail, "sig"), "wb") as f:
            f.write(sig)
        r = subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-keyform", "DER", "-inkey", der, "-rawin",
                            "-in", os.path.join(travail, "msg"), "-sigfile", os.path.join(travail, "sig")],
                           capture_output=True, text=True)
        return r.returncode == 0

    with open(enveloppe) as f:
        env = json.load(f)
    payload = base64.b64decode(env["payload"])
    sigs = [s for s in env["signatures"] if s.get("keyid") == nom]
    if env.get("payloadType") != TYPE or len(sigs) != 1:
        print("verifier DSSE : payloadType %s, %d signature(s) %s : REFUS" % (env.get("payloadType"), len(sigs), nom)); return
    sig = base64.b64decode(sigs[0]["sig"])
    bon = ok(pae(TYPE, payload), sig)
    alt = bytearray(payload); alt[len(alt) // 2] ^= 0x01
    mauvais = ok(pae(TYPE, bytes(alt)), sig)
    print("verifier DSSE (OpenSSL, clé %s de %d octets) : signature %s ; témoin altéré (un octet du payload) : %s"
          % (nom, len(brut), "VÉRIFIÉE" if bon else "REFUSÉE", "ACCEPTÉ (anomalie)" if mauvais else "refusé"))
    e = json.loads(payload)
    print("énoncé : _type %s ; predicateType %s ; %d sujet(s)" % (e.get("_type"), e.get("predicateType"), len(e.get("subject", []))))
    sujets = {s["digest"].get("sha256") for s in e.get("subject", [])}
    for fic in fichiers:
        h = hashlib.sha256(open(fic, "rb").read()).hexdigest()
        print("  sujet %s : sha256 %s… %s" % (os.path.basename(fic), h[:16], "présent dans l'énoncé" if h in sujets else "ABSENT de l'énoncé"))


if __name__ == "__main__":
    a = sys.argv
    if len(a) == 8 and a[1] == "signer":
        signer(*a[2:8])
    elif len(a) >= 5 and a[1] == "verifier":
        verifier(a[2], a[3], a[4], a[5:])
    elif len(a) == 3 and a[1] == "pae":
        print(base64.b64encode(pae(TYPE, lire_enonce(a[2]))).decode())
    else:
        raise SystemExit(__doc__)
