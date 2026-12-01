# Bornes restantes, troisième passe (01/12/2026) : proxy HTTP CONNECT de banc, écrit pour les essais GPX et NV2.
# Usage : python3 -I proxy-journal.py <port> <journal>
# N'écoute que sur 127.0.0.1. N'accepte que CONNECT (tunnel TCP, le TLS reste de bout en bout : le proxy ne voit ni les
# adresses complètes ni les contenus). Pour chaque tunnel, une ligne à l'ouverture et une à la fermeture, avec l'hôte, le
# port et les octets relayés dans chaque sens (TLS et en-têtes compris). Toute autre méthode reçoit 405, toute cible
# injoignable reçoit 502, et une ligne le note. Aucune heure n'est écrite : le script appelant horodate ses étapes.
import socket
import sys
import threading

port, journal = int(sys.argv[1]), sys.argv[2]
verrou = threading.Lock()
numero = [0]


def note(texte):
    with verrou, open(journal, "a") as f:
        f.write(texte + "\n")


def relayer(src, dst, compte, sens):
    try:
        while True:
            d = src.recv(65536)
            if not d:
                break
            dst.sendall(d)
            compte[sens] += len(d)
    except OSError:
        pass
    finally:
        try:
            dst.shutdown(socket.SHUT_WR)
        except OSError:
            pass


def client(c):
    with verrou:
        numero[0] += 1
        n = numero[0]
    s = None
    try:
        tete = b""
        while b"\r\n\r\n" not in tete:
            x = c.recv(4096)
            if not x or len(tete) > 16384:
                note(f"n{n} REFUS en-tête incomplet")
                return
            tete += x
        premiere = tete.split(b"\r\n", 1)[0].decode("latin-1").split()
        if len(premiere) != 3 or premiere[0] != "CONNECT":
            note(f"n{n} REFUS méthode {premiere[0] if premiere else '?'} (405)")
            c.sendall(b"HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\n\r\n")
            return
        cible = premiere[1]
        hote, _, p = cible.rpartition(":")
        try:
            s = socket.create_connection((hote, int(p)), timeout=30)
        except (OSError, ValueError) as e:
            note(f"n{n} ÉCHEC {cible} {type(e).__name__} (502)")
            c.sendall(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n")
            return
        s.settimeout(None)
        note(f"n{n} OUVERT {cible}")
        c.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
        compte = {"montant": 0, "descendant": 0}
        reste = tete.split(b"\r\n\r\n", 1)[1]
        if reste:
            s.sendall(reste)
            compte["montant"] += len(reste)
        t = threading.Thread(target=relayer, args=(c, s, compte, "montant"))
        t.start()
        relayer(s, c, compte, "descendant")
        t.join()
        note(f"n{n} FERMÉ {cible} montant {compte['montant']} descendant {compte['descendant']}")
    except OSError as e:
        note(f"n{n} ERREUR {type(e).__name__}")
    finally:
        for x in (c, s):
            if x is not None:
                try:
                    x.close()
                except OSError:
                    pass


serveur = socket.create_server(("127.0.0.1", port))
note(f"écoute 127.0.0.1:{port}")
while True:
    c, _ = serveur.accept()
    threading.Thread(target=client, args=(c,), daemon=True).start()
