"""Hôtes joints, relus dans une trace strace (connect, sendto, sendmmsg) ; même sortie que yarn_hotes.py, sans son expression
régulière, qui peut boucler sur certaines traces (passage 2 de yarn1_binaire.sh, 2026-12-11) :
  - chaque chaîne d'un envoi est décodée (échappements de strace : \\NNN octal, que strace écrit sur 3 chiffres quand un chiffre
    suit, et \\n \\t \\r \\v \\f \\" \\\\) ; les noms demandés au résolveur sont les suites d'étiquettes DNS (longueur, puis
    lettres, chiffres ou tirets), au moins deux, terminées par l'octet nul, lues en une passe ;
  - connexions inet hors boucle locale groupées par port, chacune testée contre les adresses que rend getaddrinfo pour les hôtes
    attendus ; connexions AF_UNIX.
Usage : python3 -I hotes_strace.py <trace> <hôte attendu>…"""
import collections, re, socket, sys

trace, attendus = sys.argv[1], sys.argv[2:]
connues = {ai[4][0] for h in attendus for ai in socket.getaddrinfo(h, 443, proto=socket.IPPROTO_TCP)}
SIMPLES = {"n": 10, "t": 9, "r": 13, "v": 11, "f": 12, '"': 34, "\\": 92}
PERMIS = set(b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")


def decode(s):
    r, i = bytearray(), 0
    while i < len(s):
        c = s[i]
        if c != "\\":
            r += c.encode("latin-1", "replace"); i += 1; continue
        j = i + 1
        while j < len(s) and j < i + 4 and s[j] in "01234567":
            j += 1
        if j > i + 1:
            r.append(int(s[i + 1:j], 8) & 0xFF); i = j
        elif i + 1 < len(s) and s[i + 1] in SIMPLES:
            r.append(SIMPLES[s[i + 1]]); i += 2
        else:
            r.append(92); i += 1
    return bytes(r)


def noms_dns(b):
    trouves, n = set(), len(b)
    for depart in range(n):
        etiquettes, i = [], depart
        while i < n and 0 < b[i] < 64 and i + 1 + b[i] <= n and all(x in PERMIS for x in b[i + 1:i + 1 + b[i]]):
            etiquettes.append(b[i + 1:i + 1 + b[i]].decode()); i += 1 + b[i]
        if len(etiquettes) >= 2 and i < n and b[i] == 0:
            trouves.add(".".join(etiquettes))
    # garder les noms entiers : un suffixe d'un nom trouvé n'est pas un nom demandé à part
    return {x for x in trouves if not any(y != x and y.endswith("." + x) for y in trouves)}


noms, ports, hors, unix = set(), collections.Counter(), collections.Counter(), collections.Counter()
for l in open(trace, errors="replace"):
    if "send" in l:
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', l):
            noms |= noms_dns(decode(m.group(1)))
    if "connect(" not in l:
        continue
    m = re.search(r'sin_port=htons\((\d+)\), sin_addr=inet_addr\("([0-9.]+)"\)', l) or \
        re.search(r'sin6_port=htons\((\d+)\).*inet_pton\(AF_INET6, "([^"]+)"', l)
    mu = re.search(r'sun_path="([^"]+)"', l)
    if m:
        port, a = m.group(1), m.group(2)
        if a.startswith("127.") or a == "::1":
            ports[f"boucle:{port}"] += 1
        else:
            ports[port] += 1
            if a not in connues:
                hors[f"{a}:{port}"] += 1
    elif mu:
        unix[mu.group(1)] += 1
print(f"noms : {' '.join(sorted(noms)) or '(aucun)'}")
print(f"connexions par port : {dict(sorted(ports.items()))}")
print(f"adresses hors de {' '.join(attendus)} : {dict(hors) or 'aucune'}")
print(f"AF_UNIX : {dict(unix) or 'aucune'}")
