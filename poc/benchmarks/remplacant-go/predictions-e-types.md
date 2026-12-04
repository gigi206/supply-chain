# Pièce E des types non mesurés : prédictions avant mesure

Écrites le 2026-12-04 à 12:58:15Z (`date -u`), avant tout essai, sur le commit `ad4f44b8` (outils installés par mise, accord
« Oui, par mise »). Demande du propriétaire : « pour les autres types, les réglages sont seulement écrits » → « ben vérifie ».

## Règles de la mesure

- Chaque essai part d'un `HOME` neuf et de caches neufs (`NUGET_PACKAGES`, `GRADLE_USER_HOME`, `CONAN_HOME`, `XDG_*` de pnpm,
  dossier global de yarn, cache de composer) : un cache de l'hôte masquerait un fichier absent de la fermeture.
- Hors réseau : `unshare -rn` (ou conteneur `--network none`).
- Le banc source `closure.env` et ne sert aucun fichier lui-même. Ce que le banc ajoute est nommé.
- Trois états par type, jamais confondus :
  1. **construit par `env`/`inject` seuls** ;
  2. **construit avec une aide du banc**, nommée ;
  3. **non construit**, avec la cause : outil, refus de la fermeture, ou chaîne de l'hôte.
- Témoin après `env`, sur une archive que le passage sain a réellement consommée.
- `fetch` et son arborescence ne changent pas (l'égalité de la pièce R en dépend). Tout changement de l'outil implique un rejeu
  entier de `rejeu_final.sh` sur le commit final.
- Un type qui ne peut être servi que par un service actif pendant la construction (registre, mandataire) est mesuré avec un
  dispositif du banc et classé « fermeture suffisante, l'outil ne le fournit pas ». L'ajout d'un tel service à l'outil change
  le contrat de la pièce E : c'est au propriétaire d'en décider.

## Prédictions

| Type | Cas | Prédiction |
|---|---|---|
| Maven | `maven_e2e` du corpus de Hermeto, complément du premier banc (372 `.pom`) | état 1 : `mvn package` passe avec `MAVEN_ARGS` seul ; le jar changé est refusé par les sommes de confiance |
| NuGet | `bitwarden/server` `src/Api` (`packages.lock.json`) | état 3 probable : le SDK 11 de l'hôte n'a pas les packs de ciblage de net8/net9, qui ne sont pas dans le verrou ; sinon état 1 avec `--configfile $CLOSURE_NUGET_CONFIG` |
| pnpm | `antfu/ni`, `unjs/defu` | état 3 en l'état : `env` n'écrit rien pour pnpm ; un registre `file://` sur `deps/npm` avec le verrou réécrit (forme de Hermeto) devrait suffire |
| yarn 2+ | Traefik `webui` (yarn 4.18.0) | état 2 au mieux : yarn 4 ne lit pas de registre `file://` et l'outil n'exécute pas yarn pour remplir son cache ; mesure par un registre local du banc |
| CMake | `EmberEmu/Hexi`, `ninja-build/ninja` | état 3 en l'état ; état 1 si `env` écrit les déclarations FetchContent (voie c du premier banc) et la variable à passer |
| meson | `CLIUtils/CLI11`, `SRombauts/SQLiteCpp` | état 1 attendu avec `MESON_PACKAGE_CACHE_DIR`, que `env` n'écrit pas encore ; ninja pris dans les roues déjà relevées du premier banc |
| Gradle | `gradle/gradle` (seul cas réel) | état 3 : 28 refus de la fermeture, et le cas (construire Gradle lui-même) dépasse la mesure |
| conan | `choll/xtr`, `XRPLF/clio` | état 3 : la fermeture n'a que les recettes, conan construit en exécutant ces recettes, qui téléchargent leurs sources |
| composer | `composer/composer` | non mesurable sans image PHP (aucune image locale, pas de PHP sur l'hôte) |
