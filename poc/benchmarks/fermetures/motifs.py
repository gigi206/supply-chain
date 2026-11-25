"""Motifs écrits des écarts avec Hermeto : (scénario, verdict, préfixe de clé) -> raison. Un écart éliminatoire sans motif reste KO."""

MOTIFS = {
    ("gomod_e2e_1_22_workspace_vendoring", "ABSENT", "golang|"):
        "module du graphe non vendoré : absent de vendor/modules.txt, donc jamais construit ni téléchargé",
    ("pip_e2e_rust_extensions", "ABSENT", "cargo|"):
        "crates des Cargo.lock cachés dans des archives source Python : lues après téléchargement seulement",
    ("yarn_e2e", "ABSENT", "npm|npm-without-deps|"): "nom réel écrit dans l'archive d'une URL : lu après téléchargement seulement",
    ("yarn_v4", "ABSENT", "npm|npm-without-deps|"): "nom réel écrit dans l'archive d'une URL : lu après téléchargement seulement",
    ("yarn_classic_e2e", "ABSENT", "npm|camelcase|"): "nom réel écrit dans l'archive d'une URL : lu après téléchargement seulement",
}

# Vrais projets (reel.py) : en plus, non éliminatoires. Go : modules de go.sum que la construction n'utilise pas (essais). uv : crates des
# Cargo.lock cachés dans les archives source, que Hermeto ne lit que pour pip.

REFUS = {
    "gomod_empty_vendor_passes_vendor_check_in_permissive_mode": "plus strict : Hermeto ne l'accepte qu'en mode permissif ; en mode strict il refuse aussi",
    "gomod_wrong_vendor_passes_vendor_check_in_permissive_mode": "plus strict : Hermeto ne l'accepte qu'en mode permissif ; en mode strict il refuse aussi",
}


def motif(scenario, verdict, cle):
    k = "|".join(str(x) for x in cle)
    return next((m for (s, v, p), m in MOTIFS.items() if s == scenario and v == verdict and k.startswith(p)), None)
