# Remplaçant : prédictions de la seconde passe (arêtes, SPDX, pièce E par type, deb, rpm)

**Écrit** le 2026-12-04T09:20:41Z (`date -u`), avant toute mesure de cette passe. Demande du propriétaire : « il est important de vérifier » (les arêtes), « ben vérifie » (la pièce E des autres types), « il ne fait pas de SPDX ? », « je veux en anglais dans le code source », « il faut que deb et rpm fonctionne ».

Référence de chaque mesure : le gestionnaire lui-même, lancé au banc seulement (jamais par l'outil), hors réseau.

| | Prédiction | Instrument |
|---|---|---|
| A1 | arêtes npm : égales à `npm ls --all --package-lock-only` aux paquets dédoublonnés près | npm 10 (mise) |
| A2 | arêtes cargo : égales au graphe de `cargo metadata --offline` (normal, build, dev) ; écarts possibles sur les dépendances propres à une cible | cargo (mise) |
| A3 | arêtes Go : incluses dans `go mod graph` ramené aux versions retenues ; moins nombreuses (seuls les go.mod de la fermeture) | go 1.24.7 |
| A4 | arêtes deb : l'ensemble atteint depuis chaque paquet (Depends, Pre-Depends) égal à celui d'`apt-get -s install` sur un état vide, sauf où un paquet virtuel a plusieurs fournisseurs dans la fermeture (l'outil relie tous les fournisseurs) | apt de la racine Debian 13 locale |
| A5 | témoin négatif : une arête retirée du verrou ou de l'index est vue par le banc | banc |
| S1 | SPDX 2.3 : écrit à chaque fetch ; contrôle interne sans faute (identifiants, DESCRIBES, relations) ; lu par grype 0.104.1 | banc, grype |
| E1 | pip, cargo, bundler, NuGet, yarn 1 : construction ou installation hors réseau (`unshare -rn`) depuis la fermeture et `closure env` ; échec sur une archive valide modifiée | outils de l'hôte ou de l'image Hermeto locale |
| E2 | Maven, pnpm, yarn 2+, composer, conan, Gradle : non tentés faute de l'outil, ou réglage manquant à écrire ; dits comme tels | — |
| D1 | deb : 162 paquets du verrou de la 06 fermés et contrôlés trois fois (verrou, index, InRelease épinglé) | déjà passé pendant la mise au point : pas une prédiction |
| D2 | deb : mmdebstrap (racine Debian 13 locale) construit une racine hors réseau depuis la fermeture seule | mmdebstrap |
| R1 | rpm : repodata écrit en Go ; dnf (racine Rocky 9.8 locale) installe hors réseau depuis la fermeture seule | dnf |
| R2 | rpm : mêmes fichiers sous deps/rpm et mêmes composants que Hermeto 0.65.1 (image locale) sur le même rpms.lock.yaml | hermeto |
| X1 | décodeur xz écrit à la main : égal à `xz -d` sur tous les .xz rencontrés (data.tar.xz et control.tar.xz des 162 .deb) | xz 5 |
