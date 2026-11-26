"""Lecteur YAML strict, réduit à ce qu'écrivent yarn, pnpm et les listes de fichiers : tout le reste est refusé.

Lus : dictionnaires et listes en bloc, {a: b} et [a, b] sur une ligne, chaînes nues ou entre guillemets, blocs | et |-, commentaires.
Refusés : tabulations, blocs > et |+, ancres, alias, étiquettes, clés en double, fusion <<, plusieurs documents, indentation incohérente,
marqueurs de document (« --- » ou « ... » en colonne 0 suivi d'un blanc ou de la fin, sauf « --- » nu en ligne 1).
Toute valeur est une chaîne, sauf {} [] et le vide (None) : aucun type n'est deviné (une version 1.10 reste « 1.10 »).
"""
import json
import re


class Illisible(ValueError):
    pass


def _ligne(s, n):
    """Retire un commentaire hors guillemets ; refuse les tabulations d'indentation."""
    if "\t" in s[:len(s) - len(s.lstrip())]:
        raise Illisible(f"ligne {n} : tabulation")
    q = None
    for i, c in enumerate(s):
        if q:
            if c == "\\" and q == '"':
                s2 = s[i + 1:i + 2]
                if s2 == '"':
                    return _ligne_lente(s, n)
            elif c == q:
                q = None
        elif c in "'\"" and (i == 0 or s[i - 1] in " {[,:-"):
            q = c
        elif c == "#" and (i == 0 or s[i - 1] == " "):
            return s[:i].rstrip()
    return s.rstrip()


def _ligne_lente(s, n):
    """Comme _ligne, avec les échappements de guillemets."""
    i, q = 0, None
    while i < len(s):
        c = s[i]
        if q == '"' and c == "\\":
            i += 2
            continue
        if q:
            q = None if c == q else q
        elif c in "'\"" and (i == 0 or s[i - 1] in " {[,:-"):
            q = c
        elif c == "#" and (i == 0 or s[i - 1] == " "):
            return s[:i].rstrip()
        i += 1
    return s.rstrip()


class _Flux:
    """Analyse d'une valeur sur une ligne."""

    def __init__(self, s, n):
        self.s, self.i, self.n = s, 0, n

    def ko(self, m):
        raise Illisible(f"ligne {self.n} : {m} : {self.s[:120]!r}")

    def blancs(self):
        while self.i < len(self.s) and self.s[self.i] == " ":
            self.i += 1

    def guillemets(self):
        q, j = self.s[self.i], self.i + 1
        if q == "'":
            r = ""
            while True:
                k = self.s.find("'", j)
                if k < 0:
                    self.ko("guillemet non fermé")
                r += self.s[j:k]
                if self.s[k + 1:k + 2] == "'":
                    r, j = r + "'", k + 2
                    continue
                self.i = k + 1
                return r
        while j < len(self.s) and self.s[j] != '"':
            j += 2 if self.s[j] == "\\" else 1
        if j >= len(self.s):
            self.ko("guillemet non fermé")
        brut = self.s[self.i:j + 1]
        self.i = j + 1
        try:
            return json.loads(brut)
        except ValueError:
            self.ko("échappement non prévu")

    def nu(self, fin):
        m = re.compile(r"[^" + re.escape(fin) + r"]*" if fin else r".*").match(self.s, self.i)
        r = m.group(0).strip()
        self.i = m.end()
        if r[:1] in ("&", "*", "!", "|", ">", "%", "@", "`", "?", "]", "}", "{", "[", ",", "#", "'", '"', "=") or r in ("<<", "-", ":"):
            self.ko("construction non prévue")
        if re.search(r":(\s|$)", r) or r.startswith("- ") or re.search(r"\s#", r) or "\t" in r or not r.isprintable():
            self.ko("chaîne nue non prévue")
        return r

    def valeur(self, dans=False):
        self.blancs()
        c = self.s[self.i:self.i + 1]
        if c in ("'", '"'):
            return self.guillemets()
        if c == "{":
            self.i += 1
            r = {}
            while True:
                self.blancs()
                if self.s[self.i:self.i + 1] == "}":
                    self.i += 1
                    return r
                k = self.guillemets() if self.s[self.i:self.i + 1] in ("'", '"') else self.nu(":,}{")
                self.blancs()
                if self.s[self.i:self.i + 2] != ": ":
                    self.ko("dictionnaire en ligne")
                self.i += 1
                if k in r:
                    self.ko(f"clé en double {k!r}")
                r[k] = self.valeur(True)
                self.blancs()
                if self.s[self.i:self.i + 1] == ",":
                    self.i += 1
                elif self.s[self.i:self.i + 1] != "}":
                    self.ko("dictionnaire en ligne")
        if c == "[":
            self.i += 1
            r = []
            while True:
                self.blancs()
                if self.s[self.i:self.i + 1] == "]":
                    self.i += 1
                    return r
                r.append(self.valeur(True))
                self.blancs()
                if self.s[self.i:self.i + 1] == ",":
                    self.i += 1
                elif self.s[self.i:self.i + 1] != "]":
                    self.ko("liste en ligne")
        r = self.nu(",]}" if dans else "")
        if dans and not r:
            self.ko("valeur vide en ligne")
        return None if r in ("", "null", "~") else r

    def tout(self):
        v = self.valeur()
        self.blancs()
        if self.i != len(self.s):
            self.ko("reste non lu")
        return v


_CLE = re.compile(r"""((?:'(?:[^']|'')*')|(?:"(?:[^"\\]|\\.)*")|[^\s'"#{}\[\],&*!|>%@`\-?:=][^#]*?|-[^\s#][^#]*?|\?[^\s#][^#]*?)\s*:(?:\s+(.*))?$""")


def _cle(t, n):
    """(clé, reste) si la ligne est « clé: reste », sinon None."""
    m = _CLE.match(t)
    if not m:
        return None
    k = m.group(1)
    if k[0] in "'\"":
        k = _Flux(k, n).tout()
    else:
        # clé nue : s'arrêter au premier « : » suivi d'un blanc ou de la fin
        j = re.search(r":(?:\s|$)", t)
        k, reste = t[:j.start()].strip(), t[j.end():].strip()
        return k, reste
    return k, (m.group(2) or "").strip()


def lire(texte):
    brut = texte.split("\n")
    lignes = []
    for n, s in enumerate(brut, 1):
        s = s[:-1] if s.endswith("\r") else s
        t = _ligne(s, n)
        lignes.append((n, len(t) - len(t.lstrip(" ")), t.strip(), s))
    if lignes and lignes[0][3].rstrip() == "---":
        lignes[0] = (1, 0, "", "")
    for n, _, _, s in lignes:
        if re.match(r"(?:---|\.\.\.)(?:\s|$)", s):
            raise Illisible(f"ligne {n} : marqueur de document")
    pos = 0

    def sauter():
        nonlocal pos
        while pos < len(lignes) and not lignes[pos][2]:
            pos += 1

    def bloc_texte(genre, indent):
        """Bloc | ou > : lignes plus indentées que la clé, brutes."""
        nonlocal pos
        r, base = [], None
        while pos < len(lignes):
            _, _, _, s = lignes[pos]
            if s.strip() == "":
                if s:
                    raise Illisible("bloc de texte : ligne de blancs")
                r.append("")
                pos += 1
                continue
            ind = len(s) - len(s.lstrip(" "))
            if ind <= indent:
                break
            base = ind if base is None else base
            if ind < base:
                raise Illisible("bloc de texte : indentation")
            r.append(s[base:])
            pos += 1
        while r and not r[-1]:
            r.pop()
        if any("\t" in x for x in r):
            raise Illisible("bloc de texte : tabulation")
        if pos == len(lignes) and lignes[-1][3]:
            raise Illisible("bloc de texte : fin de fichier sans retour à la ligne")
        return "\n".join(r) + ("\n" if genre == "|" and r else "")

    def valeur(reste, n, indent):
        if reste in ("|", "|-"):
            return bloc_texte(reste, indent)
        if reste:
            return _Flux(reste, n).tout()
        sauter()
        if pos < len(lignes) and (lignes[pos][1] > indent or (lignes[pos][1] == indent and lignes[pos][2].startswith("- "))):
            return bloc(lignes[pos][1])
        return None

    def bloc(indent):
        nonlocal pos
        sauter()
        if lignes[pos][2].startswith("- ") or lignes[pos][2] == "-":
            r = []
            while True:
                sauter()
                if pos >= len(lignes) or lignes[pos][1] < indent:
                    return r
                n, ind, t, s = lignes[pos]
                if ind != indent or not (t.startswith("- ") or t == "-"):
                    if ind == indent:
                        return r
                    raise Illisible(f"ligne {n} : indentation")
                reste = t[1:].lstrip()
                dec = ind + (len(t) - len(reste))
                if reste and _cle(reste, n) and reste[0] not in "{[":
                    lignes[pos] = (n, dec, reste, s)
                    r.append(bloc(dec))
                else:
                    pos += 1
                    r.append(valeur(reste, n, ind))
        r = {}
        while True:
            sauter()
            if pos >= len(lignes) or lignes[pos][1] < indent:
                return r
            n, ind, t, _ = lignes[pos]
            if ind != indent:
                raise Illisible(f"ligne {n} : indentation")
            if t.startswith("- "):
                return r
            kv = _cle(t, n)
            if kv is None:
                raise Illisible(f"ligne {n} : {t[:120]!r}")
            k, reste = kv
            if k in r or k == "<<":
                raise Illisible(f"ligne {n} : clé en double ou fusion {k!r}")
            pos += 1
            r[k] = valeur(reste, n, ind)

    sauter()
    if pos >= len(lignes):
        return None
    if lignes[pos][1] != 0:
        raise Illisible(f"ligne {lignes[pos][0]} : indentation")
    r = bloc(0)
    sauter()
    if pos < len(lignes):
        raise Illisible(f"ligne {lignes[pos][0]} : reste non lu {lignes[pos][2][:80]!r}")
    return r
