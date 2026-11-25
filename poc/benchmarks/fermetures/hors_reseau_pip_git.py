"""pip : une dépendance git (cas écrit pour l'essai), consommée hors réseau depuis le dépôt livré par l'outil, servi par insteadOf.

pip ne peut pas contrôler une empreinte pour une dépendance git (--require-hashes la refuse) : le commit est le seul contrôle.
Les dépendances de construction (flit_core) viennent d'une roue verrouillée à part.

Usage : hors_reseau_pip_git.py
"""
import pathlib
import subprocess

import fermer as F
import hors_reseau as H
import hors_reseau_git as G
import reel as R
import verrous
from verrous import commun as X

T = R.W / "pip-git"
COMMIT = "096c8d42545d3b68ea21a4f890fb2b2d8979c0bd"  # itsdangerous, celui du scénario uv_e2e de Hermeto
print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
G.vider(T)
src0 = T / "src"
src0.mkdir(parents=True)
(src0 / "requirements.txt").write_text(f"itsdangerous @ git+https://github.com/pallets/itsdangerous@{COMMIT}\n")
(src0 / "requirements-build.txt").write_text("flit_core==3.12.0 --hash=sha256:e7a0304069ea895172e3c7bb703292e992c5d1555dd1233ab7b5621b5b69e62c\n")
f, faits, b = F.fermer(src0, T / "nous", [{"type": "pip", "requirements_files": ["requirements.txt"], "requirements_build_files": ["requirements-build.txt"]}], roues=True)
print(f"fermeture|{[x['chemin'] for x in f.fichiers]}|refus {[(x['purl'], x['raison'][:90]) for x in f.refus]}")
es = [e for e in X.fusion(verrous.LECTEURS["pip"](src0, ".", {})) if e["source"] == "git"]
cfg, ds = G.depots_outil(T / "nous", T / "depots")  # dépôt livré par l'outil
for genre in ("saine", "autre commit", "objet faussé", "avec --require-hashes"):
    t = T / "t"
    G.vider(t)
    (t / "maison").mkdir(parents=True)
    envg = G.env_outil(cfg)
    if genre in ("autre commit", "objet faussé"):
        (t / "dep").mkdir()
        envg = G.reglage(t, (G.autre_commit if genre == "autre commit" else G.objet_fausse)(ds, es, t / "dep"))
    plus = "--require-hashes " if "require" in genre else ""
    c, s = H.lancer(src0, f"{H.PY} -m venv --without-pip {t}/v; {H.PY} -m pip --python {t}/v/bin/python install -q --no-index --find-links {T}/nous/deps/pip --no-cache-dir {plus}-r requirements.txt && {t}/v/bin/python -c 'import itsdangerous; print(itsdangerous.__file__[-40:])'",
                    {"PATH": "/usr/bin:/bin", "HOME": str(t / "maison"), "PIP_DISABLE_PIP_VERSION_CHECK": "1", "TMPDIR": str(t), **envg})
    l = [x.strip() for x in s.splitlines() if x.strip()]
    print(f"{genre}|code {c}|{' / '.join([x for x in l if 'ERROR' in x or 'fatal' in x or 'error' in x][:3] or l[-2:])[:330]}", flush=True)
G.vider(T / "t")
