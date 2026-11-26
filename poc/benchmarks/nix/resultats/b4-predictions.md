# Jalon B4 à sec : sample-app évaluée sur nixos-26.05, prédictions avant passage

Suite n° 1 du [relevé B3](b3-voie-x86_64.md). Le propriétaire a demandé d'avancer (« On attend quoi ? On avance ? », 26/11/2026).

**Conditions :**
- **à sec** : évaluation seulement, aucune construction ;
- **nixpkgs épinglé sur git**, selon la préférence du propriétaire : `git+https://github.com/NixOS/nixpkgs?shallow=1&rev=0dc498bfe49baeb18b0f9891e800b53bb2603193`, tête de `nixos-26.05` lue le 26/11 ;
- **même sample-app et même flake que le banc B**, dans un dossier séparé (`b4/`). Les empreintes `vendorHash` et `npmDepsHash` ne sont pas vérifiées à l'évaluation ;
- seul accès réseau : le clone superficiel de nixpkgs.

## Mesures et prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| G1 | Coût de l'épinglage git : durée du verrouillage, taille du source dans le store, croissance de `~/.cache/nix` | Le clone superficiel prend entre 1 et 10 min et fait grossir `~/.cache/nix` de 200 Mo à 2 Go ; le source dans le store pèse entre 100 et 300 Mo |
| G2 | Graines de `.#app` et `.#image` par la méthode de B2 (nom, `builder`, exécutables) | `bootstrap-tools` et `busybox` **absents** ; présents : `hex0-seed`, le binaire go.dev **1.24.13** (Go 1.26 par défaut) et un binaire Rust amont (via `prefetch-npm-deps`) |
| G3 | Nombre de dérivations de `.#app` et `.#image` | Plus que dans B2 (891 et 1 120), car la chaîne depuis `hex0` s'ajoute : entre +400 et +900 pour chacune |
| G4 | Paquets marqués non source, listés par `allowNonSourcePredicate` (trace à l'évaluation, sans refus) | Au moins le binaire Go et le binaire Rust ; `hex0-seed` **non marqué** (il ne porte pas `meta.sourceProvenance`) |
| G5 | Recherche de musl dans la fermeture de build (dérivations dont le nom contient `musl`) | Présentes (chaîne intermédiaire de `minimal-bootstrap`), mais aucune parmi les dépendances d'exécution de l'image (non mesurable sans construction : seule la fermeture de build est comptée ici) |

## Ce que B4 ne mesure pas

- Aucune construction, donc aucune durée ni reproductibilité.
- Les dépendances d'exécution réelles de l'image, qui demandent sa construction.
