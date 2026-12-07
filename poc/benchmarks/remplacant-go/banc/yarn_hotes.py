"""Hôtes joints par yarn, relus dans une trace strace (connect, sendto, sendmmsg) : noms demandés au résolveur ; connexions inet hors
boucle locale groupées par port, chacune testée contre les adresses que rend getaddrinfo pour les hôtes attendus (relues au moment de
l'appel) ; connexions AF_UNIX. Le port 0 est celui des sondes de tri d'adresses de getaddrinfo (sockets SOCK_DGRAM, mesuré le
2026-12-07 sur getent ahosts).
Usage : python3 -I yarn_hotes.py <trace> <hôte attendu>…"""
import collections, re, socket, sys

trace, attendus = sys.argv[1], sys.argv[2:]
connues = {ai[4][0] for h in attendus for ai in socket.getaddrinfo(h, 443, proto=socket.IPPROTO_TCP)}
noms, ports, hors, unix = set(), collections.Counter(), collections.Counter(), collections.Counter()
for l in open(trace, errors="replace"):
    if "send" in l:
        for m in re.finditer(r'((?:\\\d{1,3}[A-Za-z0-9-]+){2,})\\0', l):
            noms.add(".".join(re.split(r'\\\d{1,3}', m.group(1))[1:]))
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
