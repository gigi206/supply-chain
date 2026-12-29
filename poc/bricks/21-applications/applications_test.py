#!/usr/bin/env python3
"""Tests de applications.py dans un dépôt git jetable. Usage (racine du dépôt) : python3 -I poc/bricks/21-applications/applications_test.py
Hôte seul, sans réseau. Chaque cas part de exemples/sample-app.json, change une seule chose et attend un motif de refus précis."""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

RACINE = pathlib.Path.cwd()
ICI = RACINE / "poc/bricks/21-applications"
OUTIL = ICI / "applications.py"
DOSSIER = "poc/bricks/21-applications/applications"
LISTE = "poc/bricks/08-trust-plane/politique/porte/taches.yml"
EXEMPLE = json.loads((ICI / "exemples/sample-app.json").read_text(encoding="utf-8"))
ENV = {"PATH": os.environ["PATH"], "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "LC_ALL": "C"}
PUBLIER = "sha256:d21931f3807b4306a55a20488c9c6db1ef33613fa3143207f95fd7428c16b36b"   # inscrite, mais pour publier-image


class Cas(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = pathlib.Path(self.tmp.name)
        (self.d / DOSSIER).mkdir(parents=True)
        (self.d / LISTE).parent.mkdir(parents=True)
        (self.d / LISTE).write_bytes((RACINE / LISTE).read_bytes())
        self.git("init", "-q")

    def git(self, *a):
        subprocess.run(["git", "-c", "user.name=essai", "-c", "user.email=poc@supply-chain.invalid", *a], cwd=self.d, env=ENV,
                       check=True, capture_output=True)

    def ecrire(self, contenu, nom="sample-app.json"):
        (self.d / DOSSIER / nom).write_text(contenu if isinstance(contenu, str) else json.dumps(contenu), encoding="utf-8")

    def commiter(self):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "essai")

    def lancer(self, *a):
        return subprocess.run([sys.executable, "-I", str(OUTIL), *(a or ["verifier"])], cwd=self.d, env=ENV, capture_output=True, text=True)

    def refuse(self, motif, *a):
        r = self.lancer(*a)
        self.assertEqual((r.returncode, r.stdout), (1, ""), r)
        self.assertRegex(r.stderr, "^REFUS ")
        self.assertIn(motif, r.stderr)

    def variante(self, chemin, valeur):
        """Exemple avec la valeur changée (None : champ retiré)."""
        doc = json.loads(json.dumps(EXEMPLE))
        x = doc
        for c in chemin[:-1]:
            x = x[c]
        if valeur is None:
            del x[chemin[-1]]
        else:
            x[chemin[-1]] = valeur
        return doc

    def test_exemple_admis(self):
        self.ecrire(EXEMPLE)
        self.commiter()
        r = self.lancer()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("1 déclaration(s) conforme(s)", r.stdout)
        self.assertEqual(json.loads(self.lancer("source", "sample-app").stdout), {"git": {
            "url": "https://sc-stockage.poc.test:3000/workspace/sample-app.git", "revision": "6391fd437f26696847041be3226bbbf633f55a2f"}})
        self.assertEqual(self.lancer("recette", "sample-app", "image").stdout.strip(), EXEMPLE["spec"]["outputs"][0]["recipe"]["digest"])
        self.refuse("application déclarée", "source", "caddy")
        self.refuse("sortie inconnue", "recette", "sample-app", "deb")

    def test_aucune_declaration(self):
        self.commiter()
        self.assertIn("0 déclaration(s)", self.lancer().stdout)
        self.refuse("application déclarée", "source", "sample-app")

    def test_non_commitee(self):
        self.commiter()
        self.ecrire(EXEMPLE)
        self.refuse("non commité")
        self.refuse("non commité", "source", "sample-app")

    def test_modifiee_apres_commit(self):
        self.ecrire(EXEMPLE)
        self.commiter()
        self.ecrire(self.variante(["spec", "source", "commit"], "0" * 40))
        self.refuse("non commité", "source", "sample-app")
        self.git("add", "-A")
        self.refuse("non commité", "source", "sample-app")

    def test_ignoree_par_git(self):
        (self.d / ".gitignore").write_text("*.json\n", encoding="utf-8")
        self.commiter()
        self.ecrire(EXEMPLE)
        self.refuse("non commité")

    def test_liste_revue_modifiee(self):
        self.ecrire(EXEMPLE)
        self.commiter()
        with open(self.d / LISTE, "a", encoding="utf-8") as f:
            f.write("# ajout\n")
        self.refuse("non approuvé")

    def test_valeurs_refusees(self):
        s, o = ["spec", "source"], ["spec", "outputs", 0]
        for chemin, valeur, motif in [
            (["apiVersion"], "v1", "apiVersion"), (["kind"], "Component", "kind"),
            (["metadata", "name"], "caddy", "fichier sample-app.json"),
            (["status"], {}, "racine : champs"), (["spec", "publish"], True, "spec : champs"), (["spec", "closures"], None, "spec : champs"),
            (s + ["branch"], "main", "spec.source : champs"), (s + ["commit"], "main", "spec.source.commit"),
            (s + ["commit"], "6391fd43", "spec.source.commit"), (s + ["commit"], "0" * 40 + "\n", "spec.source.commit"),
            (s + ["commit"], 7, "spec.source.commit"),
            (s + ["repository"], "https://github.com/caddyserver/caddy", "spec.source.repository"),
            (s + ["repository"], "miroirs/caddy", "spec.source.repository"),
            (["spec", "closures"], [], "liste non vide"),
            (["spec", "closures", 0, "ecosystem"], "cargo", "non jugé par la porte"),
            (["spec", "closures", 0, "path"], "../x", "path"), (["spec", "closures", 0, "path"], "/x", "path"),
            (["spec", "closures"], EXEMPLE["spec"]["closures"] * 2, "en double"),
            (["spec", "closures", 0, "ecosystem"], ["gomod"], "non jugé par la porte"), (o + ["type"], ["image"], "type"),
            (o + ["type"], "deb", "type"), (o + ["repository"], "builds/vsa/sample-app", "ne publie que chez elle"),
            (o + ["repository"], "builds/caddy", "ne publie que chez elle"), (o + ["repository"], "builds/sample-app-deb", "ne publie que chez elle"),
            (o + ["repository"], "entrees/sample-app", "ne publie que chez elle"),
            (o + ["recipe", "task"], "construire-image-caddy", "la sécurité tient à ce nom"),
            (o + ["recipe", "digest"], "sha256:" + "1" * 64, "absente de la liste revue"),
            (o + ["recipe", "digest"], PUBLIER, "absente de la liste revue"),
            (o + ["recipe", "digest"], "latest", "recipe.digest"),
            (["spec", "outputs"], EXEMPLE["spec"]["outputs"] * 2, "en double"),
        ]:
            with self.subTest(chemin=chemin, valeur=valeur):
                self.ecrire(self.variante(chemin, valeur))
                self.commiter()
                self.refuse(motif)

    def test_champ_en_double(self):
        t = json.dumps(EXEMPLE).replace('"commit": "', '"commit": "' + "0" * 40 + '", "commit": "')
        self.ecrire(t)
        self.commiter()
        self.refuse("champ en double : commit")

    def test_json_illisible(self):
        self.ecrire("{")
        self.commiter()
        self.refuse("sample-app : ")

    def test_deux_applications(self):
        self.ecrire(EXEMPLE)
        autre = self.variante(["metadata", "name"], "autre")
        self.ecrire(autre, "autre.json")
        self.commiter()
        self.refuse("autre : spec.outputs[0].repository")
        autre["spec"]["outputs"][0]["repository"] = "builds/autre"
        self.ecrire(autre, "autre.json")
        self.commiter()
        self.assertIn("2 déclaration(s) conforme(s)", self.lancer().stdout)

    def test_deux_sorties_meme_depot(self):
        s = EXEMPLE["spec"]["outputs"][0]
        self.ecrire(self.variante(["spec", "outputs"], [s, {**s, "name": "image-2"}]))
        self.commiter()
        self.refuse("toutes applications")

    def test_hors_de_la_racine(self):
        self.ecrire(EXEMPLE)
        self.commiter()
        r = subprocess.run([sys.executable, "-I", str(OUTIL), "verifier"], cwd=self.d / "poc", env=ENV, capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("racine du dépôt", r.stderr)

    def test_fichier_etranger(self):
        self.ecrire(EXEMPLE)
        self.ecrire("x", "note.txt")
        self.commiter()
        self.refuse("fichier inattendu")

    def test_lien_symbolique(self):
        (self.d / DOSSIER / "sample-app.json").symlink_to("/dev/null")
        self.commiter()
        self.refuse("fichier inattendu")


if __name__ == "__main__":
    unittest.main()
