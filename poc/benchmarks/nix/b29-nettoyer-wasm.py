#!/usr/bin/env python3
"""Jalon B29 (28/11/2026) : retire le wasm compilé en amont d'un arbre de paquets npm dépaquetés (règle « Oui tout wasm »).

- Chaque suite base64 qui commence par l'en-tête wasm (AGFzbQ) est décodée. Si son sha256 est celui du wasm
  d'es-module-lexer 2.3.1 intégré à vite, elle est remplacée par le base64 de NOTRE module (argument 2) ; sinon elle est
  remplacée par une chaîne vide (un chargement éventuel échoue).
- Les fichiers dont les 4 premiers octets sont l'en-tête wasm, ELF, PE ou Mach-O sont supprimés.
- Rien n'est exécuté. Un compte rendu par fichier est écrit sur la sortie standard.
Usage : b29-nettoyer-wasm.py <arbre> <notre lexer.wasm>
"""
import base64
import hashlib
import os
import re
import sys

ARBRE, NOTRE = sys.argv[1], sys.argv[2]
AMONT_2_3_1 = "04270c743e8822ce7f7f797ae127f2f0b88160ca82022559a99cb2b76438067b"
notre = open(NOTRE, "rb").read()
notre_b64 = base64.b64encode(notre).decode()
print(f"notre module : {len(notre)} octets, sha256 {hashlib.sha256(notre).hexdigest()}")
MOTIF = re.compile(rb"AGFzbQ[A-Za-z0-9+/=]*")
MAGIQUES = (b"\x00asm", b"\x7fELF", b"MZ", b"\xfe\xed\xfa\xce", b"\xfe\xed\xfa\xcf", b"\xce\xfa\xed\xfe", b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
remplaces = retires = supprimes = 0
for racine, _, fichiers in os.walk(ARBRE):
    for f in sorted(fichiers):
        p = os.path.join(racine, f)
        rel = os.path.relpath(p, ARBRE)
        if os.path.islink(p):
            continue
        b = open(p, "rb").read()
        if any(b.startswith(m) for m in MAGIQUES) and not (b.startswith(b"MZ") and p.endswith((".js", ".json", ".md", ".txt"))):
            # Java .class (cafebabe) et MZ en texte exceptés par extension ; tout le reste est supprimé.
            if b.startswith(b"\xca\xfe\xba\xbe") and p.endswith(".class"):
                continue
            os.chmod(p, 0o644); os.remove(p); supprimes += 1
            print(f"supprimé (en-tête {b[:4].hex()}) : {rel}")
            continue
        if b"AGFzbQ" not in b:
            continue
        def remplacer(m):
            global remplaces, retires
            brut = m.group(0)
            try:
                d = base64.b64decode(brut + b"=" * (-len(brut) % 4))
            except Exception:
                d = b""
            h = hashlib.sha256(d).hexdigest()
            if h == AMONT_2_3_1:
                remplaces += 1
                print(f"remplacé par le nôtre ({len(d)} o, {h[:16]}…) : {rel}")
                return notre_b64.encode()
            retires += 1
            print(f"retiré ({len(d)} o, {h[:16]}…) : {rel}")
            return b""
        nb = MOTIF.sub(remplacer, b)
        os.chmod(p, 0o644)
        open(p, "wb").write(nb)
print(f"bilan : {remplaces} remplacé(s), {retires} retiré(s), {supprimes} fichier(s) supprimé(s)")
