# Revue de l'ADR 0009

Ouverte le 2026-12-23T14:10:48Z, sur le choix du propriétaire (« 1 », revue de l'ADR 0009). Le statut n'est pas changé par ce texte.

## Témoin P-Grype, joué pendant la revue

Le cadrage ([README.md](README.md), section 6) demande que Grype 0.104.1 lise chaque SBOM produit. Nos textes le donnent non joué, « base de
Grype absente du poste ». **C'est faux aujourd'hui** : une base valide, construite le 30 novembre, est dans le banc des fermetures
(`~/.cache/supply-chain-argo-l3/cdx-temoins/grype`). Le témoin se joue donc hors réseau, sans rien télécharger pour Grype.

**Prédictions**, écrites avant la mesure (`banc/grype_sbom.sh`, 15 fermetures) :

| N° | Prédiction |
|---|---|
| PG-1 | Code 0 pour chaque SBOM de closure, en CycloneDX 1.6 et en SPDX 2.3. |
| PG-2 | Les deux formats donnent les mêmes avis (identifiant, paquet, version). |
| PG-3 | Face au SBOM de Hermeto 0.64.0 du même projet, aucun avis de Hermeto ne manque chez closure. |
| PG-4 | lodash 4.17.20 donné en `generic` avec son PURL déclaré (`closure-1.0`) remonte ses avis ; sans PURL, aucun. |
| PG-5 | deb et rpm : le SBOM se lit, mais Grype a besoin de la distribution. Avis attendus avec `--distro` ; sans elle, N. |

**Limite connue d'avance** : la base date du 30 novembre. Le témoin juge la lecture des SBOM, pas l'état des avis du jour.

## Témoin N-yarn4, joué pendant la revue

Le tableau du 4 décembre le donne non rejoué : l'outil ne contrôlait alors pas la somme de yarn 4 à la récupération. Le vrai yarn télécharge
depuis le 7 décembre. **Prédiction NY-1**, écrite avant la mesure (`banc/yarn4_somme_fausse.sh`) : une somme de `yarn.lock` changée d'un
caractère fait refuser le projet (code non nul, aucun zip gardé) ; le même projet intact donne le code 0.

# Résultat de la revue (2026-12-23T14:18:04Z)

Statut inchangé : **Proposé**. « Accepté » voudrait dire : closure est l'outil retenu pour remplacer Hermeto. Ce ne serait pas une mise en
service : Hermeto 0.64.0 reste la tâche `prefetch-gomod` jusqu'à un pod d'essai réussi.

## 1. Défaut trouvé : Grype ne voit aucune faille dans les SBOM deb et rpm de closure

**Mesure** ([grype-sbom.txt](resultats/grype-sbom.txt), [grype-variantes.txt](resultats/grype-variantes.txt)) : Grype lit ces SBOM avec le code 0 et ne trouve
**aucun avis**, pour 162 paquets Debian et 222 paquets Rocky, même quand on lui donne la distribution. La base en contient pourtant : 300 lignes pour
le seul `binutils` de Debian 13. Un code 0 sans avis se lit comme « rien à signaler » : c'est pire qu'un refus.

**Causes** :
- le nom du composant porte l'espace de noms (`debian/binutils`, `rocky_enterprise_software_foundation/openssl`). C'est ce qui rend `--distro` sans effet ;
- sans `--distro`, la distribution manque aussi (rpm) ou n'est pas reconnue (`distro=trixie` pour deb).

**Face à Hermeto 0.64.0** : il écrit le nom sans préfixe. Ses SBOM rpm attendus donnent 0 avis sans option, et 119 (el8) et 25 (el7) avec `--distro`.
closure fait donc **moins bien**, et sa façade aussi (même nom, 0 avis avec `--distro`) : c'est un écart de façade qui n'était pas listé. K5 ne
comparait que les PURL.

**Deux corrections, mesurées sur des copies des SBOM, pas dans l'outil** (avis avant tri) :

| Correction | deb | rpm | Prix |
|---|---|---|---|
| nom sans préfixe, `--distro` donné à Grype | 229 | 735 | celui qui lance Grype doit connaître la distribution ; PURL inchangées, comme Hermeto |
| nom sans préfixe et distribution dans le PURL (`distro=debian-13`, `distro=rocky-9`) | 229 | 735 | rien à savoir pour Grype ; pour rpm, les PURL ne sont plus égales à celles de Hermeto (222 sur 222 aujourd'hui, K5) |

**Second défaut, du même genre** : closure nomme la racine du SBOM comme le dossier des sources. En SPDX, si ce nom est aussi celui d'une dépendance, Grype
perd ses avis : pour lodash, les 4 vrais disparaissent et 3 sans version les remplacent, avec le code 0. Racine renommée : les 4 reviennent. Le
CycloneDX n'est pas touché.

**Portée** : le service n'utilise que gomod et npm, dont les noms sont justes ; seul le défaut de racine peut les toucher, en SPDX. Corriger change l'outil : cadrage,
prédictions, tests, puis rejeu complet. Rien n'est corrigé.

## 2. Prédictions des deux témoins joués

| N° | Verdict | Mesure |
|---|---|---|
| PG-1 | **tenue** | 15 fermetures, 30 SBOM, code 0 partout |
| PG-2 | **14 sur 15** | lodash en SPDX : second défaut de la section 1 |
| PG-3 | **non tenue** sur 3 projets sur 9 | voir ci-dessous |
| PG-4 | **tenue en CycloneDX** | 4 avis avec PURL, 0 sans ; en SPDX, voir PG-2 |
| PG-5 | **non tenue** | 0 avis même avec `--distro` : section 1 |
| NY-1 | **tenue** | une somme changée : yarn refuse (`YN0018`), code 2, aucun zip gardé ; projet intact : code 0, 622 fichiers ([yarn4-somme-fausse.txt](resultats/yarn4-somme-fausse.txt)) |

**PG-3, en détail** :
- **pnpm-ni** : Hermeto écrit le nom sans la portée npm (`katex` pour `@types/katex`). Ses 10 avis absents de closure portent sur ces noms
  tronqués. closure en trouve 3 que Hermeto ne remonte pas (`@vitest/mocker`, `@humanfs/node`).
- **go-oras et go-yq** : un avis sur `net/http` sans version, parce que Hermeto liste les paquets de la bibliothèque standard. closure ne les liste
  pas (écart K4 déjà connu). Sans version, cet avis sort quel que soit le Go employé.
- **go-oras** : l'avis sur le module principal sort des deux côtés ; seule la version écrite diffère.
- **uv-docker** : 12 avis de plus chez closure, sur les crates Rust des sdists.

Non lancés sous Grype : les fermetures Maven, composer, NuGet, Gradle, conan, poetry et Pipfile. Un PURL Maven déclaré en `generic` remonte ses avis.

## 3. Témoins exigés par le cadrage, état d'aujourd'hui

| Témoin | État | Ce qui le montre |
|---|---|---|
| P-corpus | **en partie** | gomod : 19 scénarios de Hermeto, 12 égaux, les autres refusés ou écarts nommés ; 7 scénarios generic, Maven et yarn 1 au rejeu ; pas « chaque scénario » de tous les types |
| P-Traefik | **sous autre forme** | `yarn-traefik`, 622 fichiers égaux à Hermeto ; commit et comptes de test2 non repris ; partie Go de Traefik non jouée |
| P-sample-app | **tenu** | zip `4d7cceff…` et `.mod` `a8921a2e…` retrouvés dans la fermeture prise pour P-Grype |
| **P-consommateurs** | **non joué** | demande le cluster (briques 05 et 06) |
| P-Grype | **joué, en partie tenu** | section 2 ; échec sur deb et rpm |
| P-hors-réseau | **sous autre forme** | construction dans un espace réseau vide |
| N-Go-1, N-Go-2 | **en partie** | zip, `.mod` et `vendor/` altérés refusés ; trois réglages, GD3, GD4C et GDP non joués |
| N-Go-3, N-npm-1, N-npm-2, N-TOFU | **tenus** | [verdicts-prototype.md](verdicts-prototype.md), section 4, et rejeu 43 |
| N-yarn4 | **tenu pour YA2**, YA4 sous autre forme | YA2 : NY-1 ; YA4 : c'est l'archive qui est altérée, pas la somme du complément (B6 du rejeu 43) |
| N-SBOM | **sans objet** | aucun générateur tiers |
| **N-mutations** | **non joué** | aucun refus du code Go n'a été neutralisé un à un |

## 4. Règles en vigueur, et le texte qui les porte

Tous les additifs cités sont dans l'[ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md) et validés, sauf mention.

| Règle | Additif |
|---|---|
| Port complet en Go, à nous, un seul binaire (O3) | 2026-12-04T00:07:24Z |
| Les vrais binaires téléchargent ; aucun code de paquet ni de projet ne s'exécute ; closure contrôle ensuite chaque fichier | 2026-12-06T22:23:02Z |
| closure garde le téléchargement de generic, rpm et deb | même additif, 22:32:42Z |
| gomod, yarn 2+ par le vrai registre | même additif, suites du 07/12 |
| npm 10, mandataires et identifiants sur option | 2026-12-08T11:30:59Z |
| cargo, pnpm, pip 26 (roues), yarn 1.22.22, Maven 3.10 | 08, 10, 11 et 18/12 |
| rubygems **4.0** seul | 18/12 ; remplace « 3.6 » du 11/12 |
| uv : l'existant est gardé | 22/12 |
| TLS en SHA-1 refusé, Go 1.27 | 23/12 (demande « Moderniser closure ») |

**Périmés dans l'ADR** : la section « Décision : Aucune » ; « aucun gestionnaire de paquets exécuté » (depuis le 06/12) ; le refus des identifiants de
mandataire (levé le 08/12) ; « rubygems 3.6 » (18/12). Le corps devra être réécrit au moment de l'acceptation.

**Écarts au principe « vrais binaires »** :
- acceptés : uv, sdists de pip, generic, rpm, deb ;
- entrées Maven de Gradle : au client de closure, dans le chapitre Maven validé (D1) ;
- poetry et Pipfile : comme uv d'après le code, roues par le vrai pip et sdists par closure ; roues d'un `poetry.lock` jamais mesurées ;
- **jamais décidés** : composer, NuGet, conan, meson, CMake, et le reste de Gradle. closure télécharge lui-même. Le cadrage du 06/12 les laisse à N et aucun
  chapitre ne les a repris. Aucun n'est un type du service.

## 5. Coût d'entretien, compté

- 27 839 lignes de Go hors tests et 6 822 de tests, contre 3 071 lignes de Python pour le prototype porté ; aucune dépendance tierce ; un seul auteur, aucune relecture
  indépendante du code retrouvée dans nos textes.
- Portes de version étroites : npm 10, pip 26, rubygems 4.0, yarn 1.22.22, Maven 3.10. La mise à niveau de l'hôte du 15/12 a déjà arrêté bundler, d'où une
  réouverture de chapitre.
- Tout changement demande un rejeu complet d'une heure environ. Il y en a eu 43.
- « Plus rapide » n'est pas mesuré face à Hermeto.

Le critère du 27/11 (« fait mieux sur ses manques, pour un coût d'entretien acceptable ») a donc deux moitiés. La première est mesurée, au défaut de la section 1
près. La seconde est un jugement du propriétaire.

## 6. Ce qui a bougé dehors (relevé du 2026-12-23, 14:06Z à 14:07Z, lu et non mesuré)

- Hermeto **0.66.0** est sorti le 15/12 : backend uv, espaces de travail npm. Notre façade est comparée à la 0.64.0.
- Le service est en **0.64.0**, dans les plages des trois avis publics corrigés en 0.65.1. Ils touchent bundler, pnpm et yarn, pas gomod ni npm ; mais le banc F1
  de la brique 03 (`traefik.sh`) lance Hermeto 0.64.0 en yarn, sur l'hôte.
  Tant que Hermeto reste en service, sa montée de version est un travail à part.
- Go **1.27.5** est publié ; closure est compilé en 1.27.3.

## Additif du 2026-12-23T14:49:45Z : les deux défauts sont corrigés

Décision : « Corriger d'abord les deux défauts ». Cadrage, mesures et verdicts : [cadrage-noms-sbom.md](cadrage-noms-sbom.md).

**Les chiffres 229 et 735 de la section 1 étaient un plancher, pas la correction.** Face aux vrais paquets installés, lus par syft, il manquait encore
181 failles Debian sur 410 et 52 rpm sur 634, faute du paquet source. Les SBOM propres de closure égalent maintenant cette référence : 410 et 634,
pour un verrou deb au seul dépôt principal. Les autres dépôts étaient refusés ; ils sont pris depuis `c32c4143` (même cadrage, « tous les dépôts »).

## 7. Non mesuré

- closure dans le cluster : pod d'essai, tâche Tekton, consommation par la 05 et la 06.
- Le vrai Nexus avec le binaire en vigueur.
- Une image pour un autre type que gomod et npm.

## 8. Décisions qui restent

1. **Corriger les deux défauts de la section 1** (noms deb et rpm, racine) avant l'acceptation, ou les garder en réserve nommée. Recommandé : corriger,
   car ils cachent des failles en silence et closure y fait moins bien que Hermeto.
2. **Q7** : l'image ([bilan](bilan-image-prefetch.md), section 6). L'essai du 23/12 valide A1, B1 et C1 sur l'hôte. **Tranchée le 2026-12-23** : « Sur l'hôte (Reco.) ».
3. **Choix jamais confirmés** ([verdicts-suite.md](verdicts-suite.md), section 10) : nom `closure`, format `debs.lock.yaml`, `if` et `unless` de rpm en arêtes
   optionnelles, liste SPDX tirée de l'image cdxgen, « `provided` vaut `build` ». **Confirmés le 2026-12-23**, trois retouches
   groupées au prochain rejeu (verdicts-suite.md, section 11).
4. **Types jamais décidés** de la section 4.
5. **Statut de l'ADR**, en dernier, sur un texte réécrit qui porte les réponses précédentes et nomme les témoins non tenus. **Texte réécrit le 2026-12-23**,
   l'ancien gardé sans changement sous « Historique ». **Accepté le 2026-12-23** : « Accepter avec ses réserves (Reco.) ».

**À la fusion** : l'ADR 0009 n'est pas sur la branche principale, et l'index des ADR ne liste ni 0008 ni 0009.

## Additif du 2026-12-23T19:28:40Z : les types jamais décidés, relus

Fait à sec, d'après le code, le rejeu 45 et les bancs de novembre. Aucune mesure nouvelle, sauf la façade.

**Commun aux six types, et à poetry et Pipfile** : closure télécharge lui-même et contrôle chaque fichier ; neuf vrais projets donnent les mêmes fichiers et les mêmes refus que l'oracle Python (rejeu 45,
43 cas sur 43 ; « égal » ne veut pas dire « complet »). La façade les **refuse tous** (essayé, type par type) : la tâche en service ne peut pas les atteindre. Aucun n'est un type du service.

| Type | Preuve portée par le verrou | Construction hors réseau depuis la sortie de closure |
|---|---|---|
| meson, CMake | empreinte de chaque archive | **mesurée** au rejeu 45, 2 projets chacun ; archive changée refusée par l'outil d'origine |
| NuGet | sha512 partout | non mesurée ; `nuget.config` est écrit, jamais essayé |
| composer | commit git, sans empreinte d'archive | non mesurée ; aucun réglage écrit |
| conan | révision de recette seulement, ni adresse ni empreinte de fichier | non mesurée ; aucun réglage écrit |
| Gradle (`verification-metadata.xml`) | sha256, quelques entrées par PGP seul | non mesurée ; aucun réglage écrit ; le chemin par `.module` n'est joué par aucun banc du rejeu |
| poetry, Pipfile | empreintes de chaque fichier | non mesurée ; roues par le vrai pip sur option (jamais mesuré pour eux), sdists par closure comme pour uv |

« Le reste de Gradle » désigne les fichiers de `verification-metadata.xml` : closure les cherche dans les dépôts Maven d'un réglage relu.

**Avec l'outil d'origine** : pour conan, Gradle, NuGet et CMake, lire le projet revient à évaluer du code (recette Python, scripts, cibles MSBuild, `CMakeLists.txt`). C'est **déduit**, aucune commande
sûre n'a été cherchée. php et meson manquent sur l'hôte.

**Mesuré en novembre avec l'oracle, pas avec closure** : composer installé hors réseau 2 fois sur 2, mais un zip changé y passe sans refus.

**Proposition** : closure garde ces téléchargements, écart au principe « vrais binaires » nommé, comme pour generic, rpm, deb (D1) et uv. Ils restent **hors service** : un type passe par son propre
chapitre avant d'entrer en service, comme le veut déjà A1 de Q7.

**Réponse du propriétaire (relevée le 2026-12-23T19:36:18Z)** : **« Garder, hors service (Reco.) »**. closure garde le téléchargement de composer, NuGet, conan, meson, CMake, Gradle (`verification-metadata.xml`), poetry et
Pipfile : écart au principe « vrais binaires » nommé et accepté. Ils restent hors service ; chacun passe par son chapitre avant d'y entrer.

**Revue close (relevé le 2026-12-23T19:41:41Z)** : ADR 0009 **Accepté** avec ses réserves (« Accepter avec ses réserves (Reco.) »). Rien n'est mis en service.
