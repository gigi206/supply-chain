# Bornes restantes, quatrième passe (01/12/2026) : faux résolveur DNS de banc, écrit pour l'essai GRN.
# Usage : python3 -I dns-nxdomain.py <journal>
# Écoute en UDP sur 127.0.0.1:53 ; à lancer dans un espace de noms réseau sans privilège (unshare -rn), où le port 53 se lie.
# Répond NXDOMAIN (RCODE 3) à toute question, en recopiant l'identifiant, le drapeau RD et la question, sans réponse,
# autorité ni section additionnelle. Une ligne par question reçue : « REQ <nom> <type> », ou « ILLISIBLE <octets> ». Aucune
# heure n'est écrite : le script appelant horodate ses étapes.
import socket
import struct
import sys

journal = sys.argv[1]
TYPES = {1: "A", 28: "AAAA", 5: "CNAME", 33: "SRV", 16: "TXT", 65: "HTTPS"}


def note(texte):
    with open(journal, "a") as f:
        f.write(texte + "\n")


def question(paquet):
    i, etiquettes = 12, []
    while True:
        n = paquet[i]
        if n == 0:
            i += 1
            break
        if n & 0xC0:
            raise ValueError("compression dans une question")
        etiquettes.append(paquet[i + 1:i + 1 + n].decode("ascii", "replace"))
        i += 1 + n
    qtype, _ = struct.unpack("!HH", paquet[i:i + 4])
    return ".".join(etiquettes), qtype, paquet[12:i + 4]


s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.bind(("127.0.0.1", 53))
note("écoute 127.0.0.1:53 (UDP)")
while True:
    paquet, origine = s.recvfrom(4096)
    try:
        ident, drapeaux, qd = struct.unpack("!HHH", paquet[:6])
        if qd != 1:
            raise ValueError("nombre de questions")
        nom, qtype, q = question(paquet)
    except (ValueError, IndexError, struct.error):
        note(f"ILLISIBLE {len(paquet)}")
        continue
    note(f"REQ {nom} {TYPES.get(qtype, qtype)}")
    reponse = (0x8000 | (drapeaux & 0x7800) | (drapeaux & 0x0100) | 0x0080 | 3)
    s.sendto(struct.pack("!HHHHHH", ident, reponse, 1, 0, 0, 0) + q, origine)
