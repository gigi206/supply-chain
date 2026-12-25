# Brique 16, Ubuntu 24.04 : L2c, verrou noble pour sbuild 0.89.3, prédictions

Écrit le 25/12/2026 (2026-12-25T20:16:28Z), à sec, après « 1 » du propriétaire (20:12:55Z), soit « Racine Debian 13 (Reco.) » ([question](u24-sortie2-question.md)). Hôte seul, sans réseau, sudo ni cluster.

## Ce qui change depuis [L2](u24-l2-predictions.md)

Lu dans sbuild 0.89.3 (`06/lintian/chroot`) :
- `CORE_DEPENDS` vaut `build-essential:native` seul ;
- `fakeroot:native` vient dans une **seconde étape**, parce que dpkg-dev 1.22.6 est antérieur à 1.22.12 (`Build.pm`, lignes 2543 à 2565) ;
- `dumb-init` n'est cité nulle part.

Chaînes passées à apt : `debhelper-compat (= 13), build-essential`, puis `fakeroot`. Entrées et outil inchangés. L'ancien verrou devient [`verrou-deb-sbuild085.txt`](../ubuntu2404/verrou-deb-sbuild085.txt).

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| LC-1 | Entrées égales à celles de L2 ; aucun réseau ; 0 fichier de sbuild 0.89.3 ne cite `dumb-init` | haute |
| LC-2 | Étape 1 : 32 paquets installés, 0 retrait ni mise à niveau | haute (LU-13) |
| LC-3 | Étape 2 : `fakeroot 1.33-1` et `libfakeroot 1.33-1` ; ni `pseudo` ni `dumb-init` | haute |
| LC-4 | F = {`fakeroot`, `libfakeroot`} | haute |
| LC-5 | Verrou de **152** lignes, égal à celui de L2 moins la ligne de `dumb-init` | haute |
| LC-6 | **Aucun** paquet de `universe` | haute |
| LC-7 | Boucle fermée : mêmes paquets, même clôture | haute |
| LC-8 | Ni `nodejs` ni `libnode*` | haute |
| LC-9 | Aucun paquet exclu ; lignes déjà dans le chroot égales à l'octet | haute |

Un KO : le verrou n'est pas écrit. LC-3 en échec (`pseudo`) : question avant P.

**Limite** : c'est une simulation d'apt, pas sbuild. Le vrai build est jugé au banc de D.

## Relectures

Texte et script relus par le conseiller sur `37a7eac2`, avant le lancement. Retouche faite ensuite, **non relue** : le mot « candidat » dans le journal. Écart de forme : prédictions et script sont dans le même commit, et le script a été écrit avant ses prédictions.

## Résultat (25/12/2026) : tenue, 0 écart

Passage unique, de 20:21:12Z à 20:21:38Z, sur `bb3d6468` ([journal](u24-l2c.log)) : 41 OK, 0 KO, 0 écart. **LC-1 à LC-9 tenues.**

- 32 puis 2 paquets installés ; F = {`fakeroot 1.33-1`, `libfakeroot 1.33-1`}.
- **Verrou** : [`ubuntu2404/verrou-deb.txt`](../ubuntu2404/verrou-deb.txt), **152 lignes**, sha256 `547b71f1…`. C'est celui de L2 moins `dumb-init`. **Aucun paquet de `universe`.**
- Il reste « candidat » jusqu'au banc de D.
