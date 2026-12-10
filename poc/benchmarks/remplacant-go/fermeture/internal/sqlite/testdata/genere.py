"""Génère testdata/index.db et testdata/index.keys pour les tests de internal/sqlite, par le sqlite3 de Python (donnée de test
commitée ; le script reste à côté pour la refaire). Base en WAL (en-tête 2 et 2, comme l'index.db de pnpm 12.26.0, phase 5),
pages de 1024 octets : B-arbre d'index à plusieurs niveaux (cellules intérieures portant des lignes), pages de débordement
(données de 2000 à 4000 octets), une table à rowid à côté, une table d'alias comme celle de pnpm.
Usage : python3 -I genere.py <dossier testdata>"""
import base64, hashlib, os, sqlite3, sys

d = sys.argv[1]
db = os.path.join(d, "index.db")
for x in (db, db + "-wal", db + "-shm"):
    if os.path.exists(x):
        os.remove(x)
c = sqlite3.connect(db)
c.execute("pragma page_size=1024")
c.execute("pragma journal_mode=wal")
c.execute("create table package_index (key TEXT PRIMARY KEY, data BLOB NOT NULL) WITHOUT ROWID")
c.execute("create table package_index_alias (key TEXT PRIMARY KEY, target TEXT NOT NULL) WITHOUT ROWID")
c.execute("create table ordinaire (a INTEGER, b TEXT)")
cles = []
for i in range(400):
    h = base64.b64encode(hashlib.sha512(str(i).encode()).digest()).decode()
    k = f"sha512-{h}\tpaquet-{i}@1.{i % 7}.{i % 3}"
    n = 2000 + (i * 37) % 2000 if i % 50 == 0 else (i * 13) % 90
    data = hashlib.shake_256(str(i).encode()).digest(n)
    c.execute("insert into package_index values (?, ?)", (k, data))
    if i % 4 == 0:
        c.execute("insert into package_index_alias values (?, ?)", (f"alias-{i}", k))
        c.execute("insert into ordinaire values (?, ?)", (i, "x" * (i % 40)))
    cles.append(k)
c.commit()
c.execute("pragma wal_checkpoint(TRUNCATE)")
c.close()
for x in (db + "-wal", db + "-shm"):
    if os.path.exists(x):
        os.remove(x)
with open(os.path.join(d, "index.keys"), "w", encoding="utf-8") as f:
    for k in sorted(cles):
        f.write(k.replace("\t", "\\t") + "\n")
h = open(db, "rb").read(100)
print(f"{os.path.getsize(db)} octets ; en-tête {h[18]} {h[19]} ; {len(cles)} clés")
