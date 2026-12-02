# Bornes restantes, quatrième passe (01/12/2026) : proxy HTTP CONNECT de banc qui termine le TLS, écrit pour NV3 et NV4.
# Usage : python3 -I proxy-mitm.py <port> <journal> <certificat> <clé>
# N'écoute que sur 127.0.0.1 et n'accepte que CONNECT (405 sinon). Après le CONNECT, il répond 200, puis fait la poignée de
# main TLS avec le client sous le certificat de banc donné (auto-signé, ALPN http/1.1 seulement). Il lit alors chaque requête
# HTTP/1.1, ouvre au besoin sa propre connexion TLS vers la cible du CONNECT (certificat vérifié par le magasin du poste,
# /etc/ssl/certs/ca-certificates.crt, avec le nom d'hôte ; ALPN http/1.1), relaie la requête et la réponse telles quelles, et
# calcule les empreintes du corps de la réponse (découpage chunked retiré, aucun décodage de Content-Encoding).
# Lignes du journal, sans heure (le script appelant horodate ses étapes) et sans partie requête des adresses :
#   CONNECT <cible>                       à la réception du CONNECT ;
#   TLS-CLIENT-ÉCHEC <cible> <raison>     poignée de main refusée ou rompue côté client ;
#   RUPTURE <cible> après <n> requêtes    connexion rompue par le client en attendant une requête (ajouté après le passage
#                                         sec-1 : curl vérifie le certificat APRÈS la poignée de main, qui aboutit donc côté
#                                         proxy ; son refus se lit comme une rupture sans aucune requête) ;
#   INACTIF <cible> ...                   120 s sans requête ;
#   REQ <méthode> <hôte> <chemin> ae=<Accept-Encoding ou aucun>
#   RÉP <hôte> <chemin> statut <code> longueur <octets du corps> encodage <Content-Encoding ou aucun> sha1 <hex> sha512 <hex>
#   ÉCHEC <cible> <type> (502)            cible injoignable ou certificat amont refusé : 502 rendu dans le tunnel ;
#   FERMÉ <cible> requêtes <n>            fin du tunnel ;
#   REFUS ... (405)                       toute méthode autre que CONNECT ;
#   ERREUR <type>                         toute autre exception.
# (Ajouté le 01/12/2026 pour la cinquième passe : 5e argument facultatif, un chemin sans partie requête, par exemple
#  /debug/-/debug-4.3.4.tgz. Pour toute réponse à ce chemin, le proxy inverse le bit de poids faible de l'octet du milieu
#  du corps (du premier morceau non vide en chunked) avant de l'envoyer au client, sans changer aucune longueur. La ligne
#  RÉP garde les empreintes du corps reçu de l'amont ; une ligne de plus est écrite :
#   ALTÉRÉ <hôte> <chemin> forme <longueur|chunked|fin> octet <position> longueur <octets> sha1 <hex> sha512 <hex>
#  avec les empreintes du corps envoyé au client. Sans 5e argument, rien ne change.)
# (Ajouté le 01/12/2026 pour la septième passe : 6e argument facultatif « gzip », avec le 5e. Pour une réponse à ce chemin,
#  de statut 200 et sans Content-Encoding, le proxy lit tout le corps avant d'envoyer quoi que ce soit, le décompresse
#  (gzip), inverse le bit de poids faible de l'octet du milieu des données du premier membre régulier de l'archive tar dont
#  le nom finit par « .js » (aucun en-tête tar ne change), recompresse (gzip, niveau 9, mtime 0) et envoie la réponse avec
#  Content-Length à la nouvelle longueur, sans Transfer-Encoding. Deux lignes de plus :
#   ALTÉRÉ <hôte> <chemin> forme gzip octet <position dans le tar décompressé> longueur <octets envoyés> sha1 <hex> sha512 <hex>
#   MEMBRE <hôte> <chemin> <nom du membre> octet <position dans le membre> <avant>-><après>
#  Si le corps ne se décompresse pas ou n'a aucun membre .js, il part tel que reçu, avec la ligne NON-ALTÉRÉ <hôte> <chemin>.
#  Sans 6e argument, rien ne change.)
# (Ajouté le 01/12/2026 pour la huitième passe : si la variable d'environnement MITM_REDIR vaut 1, toute réponse de statut
#  3xx ajoute, après sa ligne RÉP, une ligne
#   REDIR <hôte> <chemin> statut <code> vers <hôte de l'en-tête Location, ou « relative », ou « aucune »>
#  sans le chemin ni la partie requête de l'adresse cible (une adresse signée n'est jamais écrite). Sans cette variable,
#  rien ne change.)
# (Ajouté le 02/12/2026 pour la dixième passe : en mode gzip, si la variable d'environnement MITM_SUFFIXE est posée, le
#  membre altéré est le premier membre régulier non vide dont le nom finit par sa valeur, et non par « .js ». Sans cette
#  variable, rien ne change.)
# (Ajouté le 02/12/2026 pour la onzième passe, deux variables d'environnement ; sans elles, rien ne change :
#  - MITM_FORME, en mode gzip : au lieu d'inverser un bit, le proxy réécrit l'archive tar par le module tarfile (format
#    pax, en-tête global pax gardé, en-têtes pax path et linkpath des membres retirés puisque le nom est réécrit), sous
#    l'une de trois formes :
#      « ajout »   : ajoute en fin d'archive un membre régulier <premier composant>/cdx-temoin-ajout.js de 45 octets ;
#      « racine »  : renomme le premier composant de chaque membre (et de la cible d'un lien dur) en cdx-temoin-racine ;
#      « renomme » : renomme le premier membre régulier non vide dont le nom finit par le suffixe (MITM_SUFFIXE, ou
#                    « .js ») en <nom sans le suffixe>-cdx-temoin<suffixe> ;
#    puis recompresse comme en mode gzip. La ligne MEMBRE est remplacée par
#      FORME <hôte> <chemin> <forme> <détail>
#    et la ligne ALTÉRÉ porte « forme gzip-<forme> », sans octet ;
#  - MITM_OCTET, hors mode gzip : un entier, compté depuis la fin s'il est négatif. Le proxy lit tout le corps avant d'en
#    rien envoyer, inverse le bit de poids faible de l'octet à cette position, et envoie la réponse avec Content-Length à
#    la même longueur, sans Transfer-Encoding (statut 200 et sans Content-Encoding seulement, comme le mode gzip ; sinon
#    NON-ALTÉRÉ). La ligne ALTÉRÉ porte « forme octet-fixe », suivie de
#      OCTET <hôte> <chemin> position <position> sur <longueur> <avant>-><après>)
import copy
import gzip
import hashlib
import io
import os
import socket
import ssl
import sys
import tarfile
import threading
import urllib.parse
import zlib

port, journal, certificat, cle = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
a_alterer = sys.argv[5] if len(sys.argv) > 5 else None
mode_gzip = len(sys.argv) > 6 and sys.argv[6] == "gzip"
releve_redir = os.environ.get("MITM_REDIR") == "1"
suffixe_gzip = os.environ.get("MITM_SUFFIXE", ".js")
forme_gzip = os.environ.get("MITM_FORME")
octet_fixe = int(os.environ["MITM_OCTET"]) if os.environ.get("MITM_OCTET") else None
verrou = threading.Lock()
numero = [0]

cote_client = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
cote_client.load_cert_chain(certificat, cle)
cote_client.set_alpn_protocols(["http/1.1"])
cote_amont = ssl.create_default_context(cafile="/etc/ssl/certs/ca-certificates.crt")
cote_amont.set_alpn_protocols(["http/1.1"])


def note(texte):
    with verrou, open(journal, "a") as f:
        f.write(texte + "\n")


class Flux:
    """Lecture tamponnée sur une socket (TLS ou non)."""

    def __init__(self, s):
        self.s, self.tampon = s, b""

    def remplir(self):
        x = self.s.recv(65536)
        if not x:
            return False
        self.tampon += x
        return True

    def jusqua(self, fin, limite=65536):
        while fin not in self.tampon:
            if len(self.tampon) > limite or not self.remplir():
                return None
        i = self.tampon.index(fin) + len(fin)
        x, self.tampon = self.tampon[:i], self.tampon[i:]
        return x

    def exactement(self, n):
        while len(self.tampon) < n:
            if not self.remplir():
                raise ConnectionError("fin de flux avant la longueur annoncée")
        x, self.tampon = self.tampon[:n], self.tampon[n:]
        return x

    def tout(self):
        while self.remplir():
            pass
        x, self.tampon = self.tampon, b""
        return x


def entetes(tete):
    lignes = tete.decode("latin-1").split("\r\n")
    champs = {}
    for l in lignes[1:]:
        if ":" in l:
            k, v = l.split(":", 1)
            champs.setdefault(k.strip().lower(), v.strip())
    return lignes[0], champs


def chemin_seul(cible):
    if "://" in cible:
        cible = "/" + cible.split("://", 1)[1].split("/", 1)[-1]
    return cible.split("?", 1)[0].split("#", 1)[0]


def basculer(x, i):
    """Copie de x dont le bit de poids faible de l'octet i est inversé (cinquième passe)."""
    return x[:i] + bytes([x[i] ^ 0x01]) + x[i + 1:]


def relayer_reponse(amont, client, methode, alterer=False):
    """Relaie une réponse ; rend (statut, champs, corps reçu, fermer, altération ou None).
    L'altération (cinquième passe) est (forme, position, corps envoyé)."""
    tete = amont.jusqua(b"\r\n\r\n")
    if tete is None:
        raise ConnectionError("réponse amont incomplète")
    client.sendall(tete)
    premiere, champs = entetes(tete)
    statut = int(premiere.split()[1])
    corps = b""
    envoye = b""
    alteration = None
    fermer = champs.get("connection", "").lower() == "close"
    if methode == "HEAD" or statut in (204, 304) or 100 <= statut < 200:
        return statut, champs, corps, fermer, alteration
    if "chunked" in champs.get("transfer-encoding", "").lower():
        while True:
            ligne = amont.jusqua(b"\r\n")
            if ligne is None:
                raise ConnectionError("morceau chunked incomplet")
            client.sendall(ligne)
            taille = int(ligne.split(b";", 1)[0].strip(), 16)
            if taille == 0:
                while True:
                    fin = amont.jusqua(b"\r\n")
                    if fin is None:
                        raise ConnectionError("fin chunked incomplète")
                    client.sendall(fin)
                    if fin == b"\r\n":
                        break
                break
            morceau = amont.exactement(taille + 2)
            donnees = morceau[:-2]
            if alterer and alteration is None:
                alteration = ("chunked", len(corps) + taille // 2)
                donnees_envoyees = basculer(donnees, taille // 2)
            else:
                donnees_envoyees = donnees
            client.sendall(donnees_envoyees + morceau[-2:])
            corps += donnees
            envoye += donnees_envoyees
    else:
        if "content-length" in champs:
            corps, forme = amont.exactement(int(champs["content-length"])), "longueur"
        else:
            corps, forme = amont.tout(), "fin"
            fermer = True
        if alterer and corps:
            alteration = (forme, len(corps) // 2)
            envoye = basculer(corps, len(corps) // 2)
        else:
            envoye = corps
        client.sendall(envoye)
    if alteration is not None:
        alteration = (alteration[0], alteration[1], envoye)
    return statut, champs, corps, fermer, alteration


def reecrire_tar(tar, renommer=None, ajout=None):
    """Onzième passe : réécrit le tar par tarfile, au format pax, en-tête global gardé. renommer(nom) s'applique au nom de
    chaque membre et à la cible d'un lien dur ; ajout = (nom, données) ajoute un membre régulier en fin d'archive."""
    sortie = io.BytesIO()
    with tarfile.open(fileobj=io.BytesIO(tar), mode="r:") as src:
        membres = src.getmembers()
        with tarfile.open(fileobj=sortie, mode="w:", format=tarfile.PAX_FORMAT,
                          pax_headers=dict(src.pax_headers)) as dst:
            for m in membres:
                n = copy.copy(m)
                n.pax_headers = {k: v for k, v in m.pax_headers.items() if k not in ("path", "linkpath")}
                if renommer is not None:
                    n.name = renommer(m.name)
                    if m.islnk():
                        n.linkname = renommer(m.linkname)
                dst.addfile(n, src.extractfile(m) if m.isfile() else None)
            if ajout is not None:
                i = tarfile.TarInfo(ajout[0])
                i.size, i.mode, i.mtime = len(ajout[1]), 0o644, (membres[0].mtime if membres else 0)
                dst.addfile(i, io.BytesIO(ajout[1]))
    return sortie.getvalue()


def alterer_forme(tar):
    """Onzième passe : (corps envoyé, None, détail, None, None, None) selon MITM_FORME, ou None si elle ne s'applique pas."""
    with tarfile.open(fileobj=io.BytesIO(tar), mode="r:") as t:
        membres = t.getmembers()
    if not membres:
        return None
    racine = membres[0].name.split("/", 1)[0]
    if forme_gzip == "ajout":
        nom, donnees = racine + "/cdx-temoin-ajout.js", b'console.error("cdx-temoin : fichier ajoute")\n'
        if any(m.name == nom for m in membres):
            return None
        tar2 = reecrire_tar(tar, ajout=(nom, donnees))
        detail = f"{nom} longueur {len(donnees)} ; membres {len(membres)} -> {len(membres) + 1}"
    elif forme_gzip == "racine":
        nouvelle = "cdx-temoin-racine"

        def ren(n):
            return nouvelle + n[len(racine):] if n == racine or n.startswith(racine + "/") else n
        tar2 = reecrire_tar(tar, renommer=ren)
        detail = f"{racine} -> {nouvelle} ; membres {len(membres)}, dont hors racine {sum(1 for m in membres if ren(m.name) == m.name)}"
    elif forme_gzip == "renomme":
        cible = next((m for m in membres if m.isfile() and m.name.endswith(suffixe_gzip) and m.size > 0), None)
        if cible is None:
            return None
        nouveau = cible.name[: -len(suffixe_gzip)] + "-cdx-temoin" + suffixe_gzip
        if any(m.name == nouveau for m in membres):
            return None
        tar2 = reecrire_tar(tar, renommer=lambda n: nouveau if n == cible.name else n)
        detail = f"{cible.name} -> {nouveau}"
    else:
        return None
    return gzip.compress(tar2, compresslevel=9, mtime=0), None, f"{forme_gzip} {detail}", None, None, None


def alterer_octet(corps):
    """Onzième passe : (corps envoyé, position, None, None, avant, après) selon MITM_OCTET, ou None hors du corps."""
    if octet_fixe is None or not -len(corps) <= octet_fixe < len(corps):
        return None
    i = octet_fixe % len(corps)
    envoye = basculer(corps, i)
    return envoye, i, None, None, corps[i], envoye[i]


def alterer_gzip(corps):
    """Septième passe : (corps envoyé, position dans le tar, membre, position dans le membre, avant, après), ou None.
    (Onzième passe : sous MITM_FORME, la forme d'alterer_forme.)"""
    tar = gzip.decompress(corps)
    if forme_gzip is not None:
        return alterer_forme(tar)
    with tarfile.open(fileobj=io.BytesIO(tar), mode="r:") as t:
        membre = next((m for m in t.getmembers() if m.isfile() and m.name.endswith(suffixe_gzip) and m.size > 0), None)
    if membre is None:
        return None
    i = membre.offset_data + membre.size // 2
    tar2 = basculer(tar, i)
    return gzip.compress(tar2, compresslevel=9, mtime=0), i, membre.name, membre.size // 2, tar[i], tar2[i]


def relayer_reponse_gzip(amont, client, methode):
    """Septième passe : lit toute la réponse, l'altère si elle s'y prête, puis l'envoie. Rend (statut, champs, corps reçu,
    fermer, altération ou None) ; l'altération est (corps envoyé, position dans le tar, membre, position dans le membre,
    avant, après), ou () si le corps est parti tel que reçu faute de pouvoir l'altérer."""
    tete = amont.jusqua(b"\r\n\r\n")
    if tete is None:
        raise ConnectionError("réponse amont incomplète")
    premiere, champs = entetes(tete)
    statut = int(premiere.split()[1])
    fermer = champs.get("connection", "").lower() == "close"
    sans_corps = methode == "HEAD" or statut in (204, 304) or 100 <= statut < 200
    corps = b""
    if not sans_corps:
        if "chunked" in champs.get("transfer-encoding", "").lower():
            while True:
                ligne = amont.jusqua(b"\r\n")
                if ligne is None:
                    raise ConnectionError("morceau chunked incomplet")
                taille = int(ligne.split(b";", 1)[0].strip(), 16)
                if taille == 0:
                    while True:
                        fin = amont.jusqua(b"\r\n")
                        if fin is None:
                            raise ConnectionError("fin chunked incomplète")
                        if fin == b"\r\n":
                            break
                    break
                corps += amont.exactement(taille + 2)[:-2]
        elif "content-length" in champs:
            corps = amont.exactement(int(champs["content-length"]))
        else:
            corps = amont.tout()
            fermer = True
    alteration = None
    if not sans_corps and statut == 200 and corps and "content-encoding" not in champs:
        try:
            alteration = (alterer_gzip(corps) if mode_gzip else alterer_octet(corps)) or ()
        except (OSError, EOFError, tarfile.TarError, zlib.error):
            alteration = ()
    if sans_corps:
        client.sendall(tete)
        return statut, champs, corps, fermer, alteration
    envoye = alteration[0] if alteration else corps
    lignes = tete.split(b"\r\n")
    garder = [x for x in lignes[1:] if x and x.split(b":", 1)[0].strip().lower() not in (b"content-length", b"transfer-encoding")]
    client.sendall(b"\r\n".join([lignes[0]] + garder + [b"Content-Length: %d" % len(envoye), b"", b""]) + envoye)
    return statut, champs, corps, fermer, alteration


def client(c):
    with verrou:
        numero[0] += 1
        n = numero[0]
    t = s = None
    try:
        brut = Flux(c)
        tete = brut.jusqua(b"\r\n\r\n", 16384)
        if tete is None:
            note(f"n{n} REFUS en-tête incomplet")
            return
        premiere = tete.split(b"\r\n", 1)[0].decode("latin-1").split()
        if len(premiere) != 3 or premiere[0] != "CONNECT":
            note(f"n{n} REFUS méthode {premiere[0] if premiere else '?'} (405)")
            c.sendall(b"HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\n\r\n")
            return
        cible = premiere[1]
        hote, _, p = cible.rpartition(":")
        note(f"n{n} CONNECT {cible}")
        if brut.tampon:
            note(f"n{n} ERREUR octets reçus avant la réponse au CONNECT")
            return
        c.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
        c.settimeout(120)
        try:
            t = cote_client.wrap_socket(c, server_side=True)
        except (ssl.SSLError, OSError) as e:
            note(f"n{n} TLS-CLIENT-ÉCHEC {cible} {getattr(e, 'reason', None) or type(e).__name__}")
            return
        cli = Flux(t)
        amont = None
        requetes = 0
        while True:
            try:
                tete = cli.jusqua(b"\r\n\r\n")
            except TimeoutError:
                note(f"n{n} INACTIF {cible} 120 s sans requête")
                break
            except OSError as e:
                note(f"n{n} RUPTURE {cible} après {requetes} requêtes ({type(e).__name__})")
                break
            if tete is None:
                break
            ligne, champs = entetes(tete)
            methode, chemin = ligne.split()[0], chemin_seul(ligne.split()[1])
            corps_req = b""
            if "content-length" in champs:
                corps_req = cli.exactement(int(champs["content-length"]))
            requetes += 1
            note(f"n{n} REQ {methode} {hote} {chemin} ae={champs.get('accept-encoding', 'aucun').replace(' ', '')}")
            if amont is None:
                try:
                    s = socket.create_connection((hote, int(p)), timeout=30)
                    s = cote_amont.wrap_socket(s, server_hostname=hote)
                    amont = Flux(s)
                except (OSError, ValueError) as e:
                    note(f"n{n} ÉCHEC {cible} {getattr(e, 'reason', None) or type(e).__name__} (502)")
                    t.sendall(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
                    break
            amont.s.sendall(tete + corps_req)
            complet = a_alterer == chemin and (mode_gzip or octet_fixe is not None)
            if complet:
                statut, rep, corps, fermer, alteration = relayer_reponse_gzip(amont, t, methode)
            else:
                statut, rep, corps, fermer, alteration = relayer_reponse(amont, t, methode, a_alterer == chemin)
            note(f"n{n} RÉP {hote} {chemin} statut {statut} longueur {len(corps)} "
                 f"encodage {rep.get('content-encoding', 'aucun')} "
                 f"sha1 {hashlib.sha1(corps).hexdigest()} sha512 {hashlib.sha512(corps).hexdigest()}")
            if releve_redir and str(statut).isdigit() and 300 <= int(statut) < 400:
                loc = rep.get("location", "")
                vers = (urllib.parse.urlsplit(loc).hostname or "relative") if loc else "aucune"
                note(f"n{n} REDIR {hote} {chemin} statut {statut} vers {vers}")
            if complet:
                if alteration and not mode_gzip:
                    envoye, position, _, _, avant, apres = alteration
                    note(f"n{n} ALTÉRÉ {hote} {chemin} forme octet-fixe octet {position} longueur {len(envoye)} "
                         f"sha1 {hashlib.sha1(envoye).hexdigest()} sha512 {hashlib.sha512(envoye).hexdigest()}")
                    note(f"n{n} OCTET {hote} {chemin} position {position} sur {len(corps)} {avant:#04x}->{apres:#04x}")
                elif alteration and alteration[1] is None:
                    envoye, _, detail, _, _, _ = alteration
                    note(f"n{n} ALTÉRÉ {hote} {chemin} forme gzip-{forme_gzip} longueur {len(envoye)} "
                         f"sha1 {hashlib.sha1(envoye).hexdigest()} sha512 {hashlib.sha512(envoye).hexdigest()}")
                    note(f"n{n} FORME {hote} {chemin} {detail}")
                elif alteration:
                    envoye, position, membre, dans_membre, avant, apres = alteration
                    note(f"n{n} ALTÉRÉ {hote} {chemin} forme gzip octet {position} longueur {len(envoye)} "
                         f"sha1 {hashlib.sha1(envoye).hexdigest()} sha512 {hashlib.sha512(envoye).hexdigest()}")
                    note(f"n{n} MEMBRE {hote} {chemin} {membre} octet {dans_membre} {avant:#04x}->{apres:#04x}")
                elif alteration is not None:
                    note(f"n{n} NON-ALTÉRÉ {hote} {chemin}")
            elif alteration is not None:
                forme, position, envoye = alteration
                note(f"n{n} ALTÉRÉ {hote} {chemin} forme {forme} octet {position} longueur {len(envoye)} "
                     f"sha1 {hashlib.sha1(envoye).hexdigest()} sha512 {hashlib.sha512(envoye).hexdigest()}")
            if fermer or champs.get("connection", "").lower() == "close":
                break
        note(f"n{n} FERMÉ {cible} requêtes {requetes}")
    except (OSError, ValueError, IndexError) as e:
        note(f"n{n} ERREUR {type(e).__name__}")
    finally:
        for x in (t, s, c):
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
