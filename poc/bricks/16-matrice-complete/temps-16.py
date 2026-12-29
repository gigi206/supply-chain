"""Temps de la brique 16, lecture locale de git. Méthode de la 05 (temps-05-1211.log) :
dates d'auteur, somme des écarts d'au plus 1 h entre commits successifs touchant le dossier.
C'est un ordre de grandeur, pas un temps de travail relevé. Lancer depuis la racine : python3 -I temps-16.py"""
import datetime as D
import subprocess

U = D.timezone.utc
FIN = "1354160e"


def ts(s):
    return D.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=U).timestamp()


def dates(ref, dossier):
    o = subprocess.run(["git", "log", ref, "--format=%at", "--", dossier], capture_output=True, text=True, check=True)
    return sorted(map(int, o.stdout.split()))


def effort(t, h=1):
    return sum(b - a for a, b in zip(t, t[1:]) if b - a <= h * 3600) / 3600


print("# temps de la brique 16, relevé", D.datetime.now(U).strftime("%Y-%m-%dT%H:%M:%SZ"), "à", FIN)
c = dates("c2c5809", "poc/bricks/05-rpm-mock")
print(f"contrôle de la méthode, 05 à c2c5809 : {len(c)} commits, {effort(c):.2f} h (attendu 185 commits, 24.89 h)")
t = dates(FIN, "poc/bricks/16-matrice-complete")
f = D.datetime.fromtimestamp(t[-1], U).strftime("%Y-%m-%dT%H:%M:%SZ")
for nom, a, b in (
    ("brique 16 entière", "2026-12-04T22:00:45Z", f),
    ("avant Ubuntu", "2026-12-04T22:00:45Z", "2026-12-10T20:27:23Z"),
    ("Ubuntu, du choix à la clôture", "2026-12-10T20:27:23Z", f),
    ("« Finir Ubuntu », de la réponse à la fin de RV", "2026-12-18T10:09:50Z", "2026-12-28T23:24:57Z"),
    ("Debian 12, cadrage à T", "2026-12-07T08:13:51Z", "2026-12-07T12:29:35Z"),
    ("Ubuntu, du choix au dessin", "2026-12-10T20:27:23Z", "2026-12-10T21:33:36Z"),
):
    s = [x for x in t if ts(a) <= x <= ts(b)]
    print(f"{nom} : {a} à {b} ; horloge {(ts(b) - ts(a)) / 3600:.1f} h ; {len(s)} commits ; effort {effort(s):.1f} h (écarts d'au plus 2 h : {effort(s, 2):.1f} h)")
