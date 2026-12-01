# Bornes restantes, quatrième passe (01/12/2026) : proxy HTTP CONNECT de banc qui retient une cible, écrit pour l'essai GRJ.
# Usage : python3 -I proxy-filtre.py <port> <journal> <hôte:port à retenir>
# Comme proxy-journal.py (n'écoute que sur 127.0.0.1, n'accepte que CONNECT, 405 pour toute autre méthode, 502 pour une cible
# injoignable, tunnel TCP de bout en bout pour les autres cibles), sauf pour la cible nommée : la requête CONNECT est lue,
# puis aucune réponse n'est envoyée et la connexion reste ouverte jusqu'à ce que le client la ferme. C'est la figure d'un
# pare-feu qui jette les paquets, posée au niveau du proxy. Une ligne « RETENU » à la réception ; une ligne « ABANDON » quand
# le client ferme, avec la durée de la retenue en secondes (horloge monotone) et les octets reçus après l'en-tête ; une ligne
# « PLAFOND » si le client n'a pas fermé au bout de 900 s (le proxy ferme alors lui-même). Aucune heure n'est écrite : le
# script appelant horodate ses étapes.
import socket
import sys
import threading
import time

port, journal, retenue = int(sys.argv[1]), sys.argv[2], sys.argv[3]
verrou = threading.Lock()
numero = [0]
PLAFOND = 900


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


def retenir(c, n, cible, reste):
    note(f"n{n} RETENU {cible}")
    debut = time.monotonic()
    recus = len(reste)
    c.settimeout(1)
    while True:
        if time.monotonic() - debut > PLAFOND:
            note(f"n{n} PLAFOND {cible} durée {time.monotonic() - debut:.1f} s reçus {recus}")
            return
        try:
            x = c.recv(4096)
        except socket.timeout:
            continue
        except OSError as e:
            note(f"n{n} ABANDON {cible} durée {time.monotonic() - debut:.1f} s reçus {recus} ({type(e).__name__})")
            return
        if not x:
            note(f"n{n} ABANDON {cible} durée {time.monotonic() - debut:.1f} s reçus {recus}")
            return
        recus += len(x)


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
        reste = tete.split(b"\r\n\r\n", 1)[1]
        if cible == retenue:
            retenir(c, n, cible, reste)
            return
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
note(f"écoute 127.0.0.1:{port}, cible retenue {retenue}")
while True:
    c, _ = serveur.accept()
    threading.Thread(target=client, args=(c,), daemon=True).start()
