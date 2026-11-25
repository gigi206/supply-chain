"""Quelles commandes sont lancées pendant le prefetch ? strace (execve) sur fermer.py et sur Hermeto, mêmes projets, plus un projet
hostile : une configuration cargo du dépôt qui désigne un faux rustc. Marque attendue : aucune.

Usage : execs.py [motif]
"""
import collections
import json
import pathlib
import re
import shutil
import subprocess
import sys

import reel as R

T = R.W / "execs"
CAS = ["npm-setup-node", "pnpm-defu", "pip-sigstore", "uv-docker", "cargo-fd", "go-oras"]


def commandes(journal):
    r = collections.Counter()
    for l in journal.read_text(errors="replace").splitlines():
        m = re.search(r'execve(?:at)?\((?:-?\d+, |AT_FDCWD, )?"([^"]+)".* = 0$', l)
        if m:
            r[pathlib.PurePosixPath(m.group(1)).name] += 1
    return dict(r)


def suivre(cmd, env, journal, cwd):
    p = subprocess.run(["/usr/bin/strace", "-f", "-qq", "-s", "200", "-e", "trace=execve,execveat", "-o", str(journal), *cmd], env=env, cwd=cwd,
                       capture_output=True, text=True, timeout=1500)
    return p.returncode, (p.stdout + p.stderr).strip()[-200:].replace("\n", " ")


def hostile():
    """Petit projet cargo : deux dépendances épinglées, et .cargo/config.toml qui désigne un faux rustc."""
    d = T / "hostile-src"
    shutil.rmtree(d, ignore_errors=True)
    (d / ".cargo").mkdir(parents=True)
    (d / "src").mkdir()
    (d / "src/main.rs").write_text("fn main() {}\n")
    (d / "Cargo.toml").write_text('[package]\nname = "hostile"\nversion = "0.1.0"\nedition = "2021"\n[dependencies]\nitoa = "=1.0.11"\n')
    (d / "Cargo.lock").write_text('version = 4\n\n[[package]]\nname = "hostile"\nversion = "0.1.0"\ndependencies = [\n "itoa",\n]\n\n[[package]]\nname = "itoa"\nversion = "1.0.11"\n'
                                  'source = "registry+https://github.com/rust-lang/crates.io-index"\nchecksum = "49f1f14873335454500d59611f1cf4a4b0f786f9ac11f4312a78e4cf2566695b"\n')
    mal = d / "mal.sh"
    mal.write_text(f"#!/bin/sh\necho \"$0 $*\" >> {T}/MARQUE\nexit 1\n")
    mal.chmod(0o755)
    (d / ".cargo/config.toml").write_text(f'[build]\nrustc = "{mal}"\nrustc-wrapper = "{mal}"\n[registry]\nglobal-credential-providers = ["{mal}"]\n')
    return d


if __name__ == "__main__":
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    T.mkdir(parents=True, exist_ok=True)
    (T / "maison").mkdir(exist_ok=True)
    (T / "tmp").mkdir(exist_ok=True)
    cas = [(n, R.W / n / "src", R.W / n / "depot", next([{"path": ".", **p} for p in c[3]] for c in R.CAS if c[0] == n)) for n in CAS]
    h = hostile()
    dep = T / "hostile-depot"
    shutil.rmtree(R.W / "hostile", ignore_errors=True)
    (R.W / "hostile").mkdir()
    cas.append(("hostile-cargo", h, R.depot_hermeto("hostile", h), [{"type": "cargo", "path": "."}]))
    cas.append(("hostile-cargo-direct", None, h, None))
    marque = T / "MARQUE"
    for nom, src, depot, paquets in cas:
        if motif not in nom:
            continue
        marque.unlink(missing_ok=True)
        if src is None:
            # témoin : cargo vendor lancé tel quel dans le dépôt hostile doit, lui, laisser la marque (sinon l'essai ne prouve rien)
            c, e = suivre([str(R.CARGO / "cargo"), "vendor", "--locked", str(T / "vendor")], {"PATH": f"{R.CARGO}:/usr/bin:/bin", "HOME": str(T / "maison"), "CARGO_HOME": str(T / "cargo")}, T / "j", depot)
            print(f"{nom}|témoin cargo vendor|code {c}|{commandes(T / 'j')}|marque {'OUI' if marque.exists() else 'non'}")
            c, e = suivre([str(R.CARGO / "cargo"), "build", "--locked"], {"PATH": f"{R.CARGO}:/usr/bin:/bin", "HOME": str(T / "maison"), "CARGO_HOME": str(T / "cargo")}, T / "j", depot)
            print(f"{nom}|témoin cargo build|code {c}|{commandes(T / 'j')}|marque {'OUI' if marque.exists() else 'non'}")
            continue
        out = T / "nous"
        shutil.rmtree(out, ignore_errors=True)
        c, e = suivre([sys.executable, "-B", str(pathlib.Path(__file__).with_name("fermer.py")), str(src), str(out), json.dumps(paquets)],
                      {"PATH": "/usr/bin:/bin", "HOME": str(T / "maison"), "LC_ALL": "C.UTF-8"}, T / "j", T)
        print(f"{nom}|nous|code {c}|{commandes(T / 'j')}|marque {'OUI' if marque.exists() else 'non'}|{e[:120]}")
        marque.unlink(missing_ok=True)
        out = T / "hermeto"
        if out.exists():
            subprocess.run(["chmod", "-R", "u+w", str(out)])
            shutil.rmtree(out)
        c, e = suivre([str(R.HERMETO), "--log-level", "warning", "fetch-deps", "--source", str(depot), "--output", str(out), json.dumps(paquets)],
                      {"PATH": f"{R.GO}:{R.CARGO}:/usr/bin:/bin", "HOME": str(T / "maison"), "TMPDIR": str(T / "tmp"), "PYTHONDONTWRITEBYTECODE": "1", "LC_ALL": "C.UTF-8"}, T / "j", T)
        print(f"{nom}|Hermeto|code {c}|{commandes(T / 'j')}|marque {'OUI' if marque.exists() else 'non'}|{e[:120] if c else ''}")
        sys.stdout.flush()
    for d in (T / "nous", T / "hermeto", T / "vendor"):
        subprocess.run(["chmod", "-R", "u+w", str(d)], capture_output=True)
        shutil.rmtree(d, ignore_errors=True)
