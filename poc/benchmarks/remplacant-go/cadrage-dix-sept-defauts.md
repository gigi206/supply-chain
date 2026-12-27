# Correction des dix-sept défauts de closure

Demandée par le propriétaire le 2026-12-26 (« Corrige les dix-sept défauts »). Défauts décrits dans [cadrage-mutations.md](cadrage-mutations.md). Cadrage écrit le 2026-12-26T19:36:51Z, avant les essais et avant le code.

## Règles

- Les essais d'abord, en échec, puis le code, une famille par commit.
- Le code change, donc le binaire aussi. `a1f65bbb…` reste le binaire en vigueur tant que `rejeu_final.sh` n'a pas été joué en entier. Il exige 80 Go libres, il y en a 52 : ni le seuil ni l'espace ne sont touchés ici. Le nouveau binaire est un **candidat**. L'image publiée et les tâches signées ne changent pas.

## Ce qui change

| # | Endroit | Correction | Juge |
|---|---|---|---|
| 1 | `common/util.go` | un retour à la ligne dans une empreinte en base64 est refusé | oracle |
| 2 | `rpm/header.go` | index de dossier comparé sans conversion signée : refus au lieu d'un plantage | aucun |
| 3 | `debian/control.go` | la taille n'est lue que si elle est faite de chiffres décimaux | aucun |
| 4 | `sqlite.go`, valeurs | taille annoncée comparée à ce qui reste : refus au lieu d'un plantage | aucun |
| 5 | `sqlite.go`, arbre | 20 pages de profondeur au plus ; aucune page vide sauf la racine, et une racine intérieure vide seulement en page 1 | SQLite 3.55.0 |
| 6 | `lzma2.go`, bloc `01` | de nouvelles propriétés sont exigées ensuite | xz 5.8.5 |
| 7 | `lzma2.go`, 4 Gio | « début du flux » se lit sur le dictionnaire vide, plus sur un compteur de 32 bits | xz (mesuré au tri) |
| 8 | `others.go`, maven | une liste de premier niveau d'un mauvais type est refusée | oracle |
| 9 | `beyond_hermeto.go`, NuGet | `dependencies` d'un mauvais type est refusé | oracle |
| 10 | champs secondaires | voir plus bas | oracle, en partie |
| 11 | `hermeto/cli.go`, `baseurl` et `name` | ceux de closure remplacent toujours ceux de la requête | Hermeto |
| 12 | valeurs et clés d'`options.dnf` | voir plus bas | Hermeto, en partie |
| 13 | `options.dnf.<dépôt>` | refusé dès la lecture de la requête s'il n'est pas un dictionnaire (code 4) | Hermeto |
| 14 | `.build-config.json` | un champ présent d'un mauvais type est refusé (code 1) | Hermeto |
| 15 | `before.go` | un `filename` ou un `url` illisible est refusé, seulement pour un fichier dont l'empreinte est attendue | oracle |
| 16 | `settings.go` | sources à la racine `/` : le réglage est vu comme étant dedans | oracle |
| 17 | `npm.go` | tout ou rien, comme yarn 1 et Maven | aucun |

**Champs secondaires (10)**, bornés à ceux que le tri a nommés : `contentHash` de NuGet, `hashes` d'un `Pipfile.lock`, `type` et `classifier` maven d'un verrou generic, `wheels` de uv, `groups` de poetry, `dependencies` de yarn 2+, `url` d'un `sdist` ou d'un `wheel` et `source` de uv, `source.url` de composer. L'oracle s'arrête sur une partie d'entre eux. Pour uv et composer, il garde la valeur fautive : refuser est donc **un choix plus strict que lui**.

**`options.dnf` (11 et 12)**. Le vrai Hermeto, relu en octets :
- remplace `baseurl` à la place de la clé de l'utilisateur, ou l'ajoute après elles : cet ordre est gardé ;
- écrit un retour à la ligne en ligne de continuation, refuse deux clés égales à la casse près, une valeur `null` et un `%` seul, développe `%(x)s`.

closure sera **plus stricte** : elle refuse toute valeur avec un caractère de contrôle ou un `%`, toute valeur qui n'est ni un texte, ni un nombre, ni un booléen, et toute clé hors de lettres, chiffres, `_`, `-` et `.`. Hermeto écrit une clé avec un retour à la ligne telle quelle.

**`mirrorlist` et `metalink`** : trouvés en lisant pour cette correction. Hermeto les écrit, et dnf prendrait alors des paquets hors de la fermeture, comme avec `baseurl`. closure les refusera. C'est le même défaut par une autre clé, pas un dix-huitième.

**Même faute cherchée ailleurs** : `Sscan` n'a pas d'autre appel ; les autres comparaisons `s+"/"` refusent trop, jamais trop peu, quand `s` est `/`. Laissés : la taille `+12` admise par `ParseInt` dans un index deb ou une archive ar (l'empreinte est vérifiée), et les listes d'arêtes que l'oracle ne lit pas.

**À part, en dernier : modules de go absents du SBOM.** Quand go échoue, les modules de `go.sum` ne sont cités nulle part. yarn 2+ fait de même (`fetch.go`:334), par la même règle. Les deux garderont leurs entrées, refusées avec la raison du paquet, comme npm et cargo.

## Prédictions

- **DS-1** : chaque correction a au moins un essai qui échoue avant le code. Confiance haute.
- **DS-2** : après le code, `go test` est vert ; les lecteurs rendent les mêmes verdicts que le binaire en vigueur sur les vrais verrous ; sur les verrous altérés, seuls des « acceptés » deviennent des refus. Confiance moyenne.
- **DS-3** : les fermetures deb et rpm refaites depuis le cache sont identiques à celles du binaire en vigueur, fichier par fichier. Confiance haute.
- **DS-4** : `gomod_temoins.sh` reste sans KO. Confiance moyenne, à cause de la dernière correction.
- **DS-5** : dans N-mutations, aucun refus présent des deux côtés n'est perdu, et les refus ajoutés sont tenus. Les numéros de ligne changent : l'appariement se fera sur le texte du refus. Confiance moyenne.

## Additif : modules de go et de yarn 2+, écrit avant le code de cette partie

- Tout module d'un paquet refusé reste au SBOM et dans `refused`, avec la raison « gomod: package … refused: … » (ou « yarn 2+: … »). Cela vaut aussi quand l'outil **n'a pas été lancé**, parce qu'une autre entrée du verrou était déjà refusée. Quand go nomme le module fautif, ce module garde sa propre raison, citée une seule fois.
- Un module écrit par un autre paquet de la requête reste accepté.
- Écart voulu avec l'oracle, le même que pour npm : l'oracle télécharge les autres modules, closure refuse tout le paquet. Deux témoins de `temoins_suite.py` exigent aujourd'hui des refus **égaux** à ceux de l'oracle : N-Go-1 et N-TOFU. Ils exigeront que les refus de l'oracle soient tous présents, et que chaque refus en plus porte la raison du paquet. Banc modifié avant sa mesure.
- **DS-6** : N-Go-1 et N-TOFU sont OK sous cette règle avec le candidat ; avec le binaire en vigueur aussi, puisque des refus égaux la satisfont. N-Go-2 (`vendor/`) ne change pas. Confiance moyenne.

## Verdicts (2026-12-26T20:12:29Z)

Candidat `da50a7cc3077ff8606faff275c2b1a2b52175a098db8ce49cbf57499797889f9` (commit `b5425047`), Go 1.27.5. **Le binaire en vigueur reste `a1f65bbb…`** : le rejeu complet n'est pas joué.

- **DS-1 : tenue.** Chaque défaut a un essai qui échouait sur le code en vigueur (`defects_test.go`, un fichier par paquet). Douze entrées fabriquées ont été jugées par SQLite 3.55.0 et xz 5.8.5 : mêmes verdicts que les essais. Les six cas acceptés d'`options.dnf` sont égaux, octet pour octet, à ce qu'écrit Hermeto 0.64.0 (mesuré après le code).
- **DS-2 : tenue.** 21 paquets de tests verts. Vrais verrous : 251 cas, 0 écart, journal identique. Verrous altérés : 13 980 cas, 0 écart, et le même journal aux chemins près : aucune altération ne touche un champ corrigé, les essais ajoutés sont donc seuls à les exercer.
- **DS-3 : tenue, à une date près.** Fermetures deb (170 fichiers) et rpm (225 fichiers) identiques, sauf le champ `created` de `bom.spdx.json`. Cette date changeait déjà d'un passage à l'autre ; la prédiction ne la citait pas.
- **DS-4 : tenue.** `gomod_temoins.sh` : 10 OK, 0 KO, comme avant.
- **DS-5 : tenue.** N-mutations : 962 refus au lieu de 942, 822 tenus (85,4 %) au lieu de 801, aucun perdu, tous les refus ajoutés tenus (`resultats/mutations-go-12.txt` et `-comparaison.txt`). N-mutations reste **non tenu**.
- **DS-6 : tenue.** N-Go-1, N-Go-2 et N-TOFU sont OK avec les deux binaires. Sur traefik (N-TOFU), closure cite 661 refus au lieu de 45 : les 616 autres paquets du projet refusé manquaient au SBOM sans être signalés.

**Essais existants changés**, parce qu'ils tenaient l'ancien comportement : la profondeur de 64 niveaux de SQLite (remplacée), et le cas xz « state not reset », qui passe par un bloc `02` au lieu de `01`.

**Non joués avec le candidat** : le rejeu complet, donc les récupérations réelles des autres écosystèmes, la façade Hermeto de bout en bout hors rpm, et les mandataires. L'image publiée et les tâches signées portent toujours `a1f65bbb…`.

### Complément après relecture

**L'oracle a jugé les mêmes entrées fautives après le code, pas avant** comme le cadrage l'annonçait. Champ par champ :

| Défaut | L'oracle s'arrête aussi | closure est plus stricte que lui |
|---|---|---|
| 1 | base64 à retours à la ligne | |
| 8 | les quatre listes maven | |
| 9 | `dependencies` de NuGet | |
| 10 | `contentHash`, `hashes` de Pipfile, `classifier` maven, `wheels` de uv, `groups` de poetry, `dependencies` de yarn 2+ | `type` maven (l'oracle fabrique une adresse avec `['war']`), `url` d'un fichier et de `source` de uv, `source.url` de composer |
| 15 | `filename` absent ou non texte, `url` absent | `filename` vide, `url` non texte |
| 16 | sources à la racine `/` | |

L'oracle s'arrête souvent par une erreur de Python, pas par un refus écrit.

- **Défaut 14** : `options.rpm` et `options.rpm.dnf` d'un mauvais type sont aussi un choix **plus strict** que Hermeto, qui ne les refuse pas à la lecture.
- **Défaut 7** : essai ajouté, un dictionnaire rempli puis réinitialisé en cours de flux. La répétition qui suit est refusée, par closure et par xz 5.8.5.
- **Façade rpm** (`konflux_rpm.sh`, format SPDX), jouée avec les deux binaires : `hermeto.repo`, `.build-config.json` et les 222 paquets installés par dnf sont identiques ; `bom.json` aussi, aux dates près.
- **Bancs du rejeu complet** relus : ceux de go et de yarn 2+ exigent zéro refus sur des cas sains, ou comparent closure à elle-même. Aucun autre banc à adapter.
- **N-mutations** : un refus passe de « jamais atteint » à « atteint sans effet » (`closure.go`:215, module sans ligne d'archive). Deux contrôles ajoutés aux essais visent ce cas. N-mutations n'a pas été rejoué depuis ; les essais ont changé, pas le code.
- **Laissé** : quand go ou yarn 2+ n'est pas lancé, le paquet refusé n'est nommé que dans la raison de ses modules, pas par une ligne à lui dans `refused`, contrairement à npm.

## Rejeu complet 47 : prédictions, écrites avant le lancement (2026-12-27T10:36:44Z)

Le propriétaire a fait libérer la place : 128 Go libres sur `/home`, 80 exigés, seuil non touché. Référence : le rejeu 46 (`a1f65bbb…`, [journal](resultats/rejeu-final-46.log)), du 23/12.

- **R47-1** : le binaire construit porte la somme du candidat, `da50a7cc…` ; 21 paquets de tests Go réussis, 20 au rejeu 46.
- **R47-2** : aucun écart nouveau avec les oracles, Hermeto et les gestionnaires ; mêmes comptes de témoins OK et KO qu'au rejeu 46, banc par banc.
- **R47-3** : les seules lignes changées viennent des dates, durées, dossiers temporaires, aléas déjà connus du réseau et de l'ordre, du tri d'une base ou d'un dépôt mis à jour depuis le 23/12, ou de N-Go-1 et N-TOFU (refus nommés par module, voulu).
- **R47-4** : aucun refus nouveau sur un projet sain. Un seul infirme la correction en cause.

Toute ligne hors de ces cas est rejouée seule, avec les deux binaires, avant de conclure. `a1f65bbb…` reste en vigueur jusqu'au verdict.

## Rejeu 47 : verdicts et mise en vigueur (2026-12-27T11:40:15Z)

Commit `d484761f`, de 2026-12-27T10:36:47Z à 2026-12-27T11:37:23Z, code 0, VM éteintes : [rejeu-final-47.log](resultats/rejeu-final-47.log). Comparé au rejeu 46 par `banc/rejeux_compare.sh`, puis chaque valeur variable confrontée aux rejeux 28 à 46.

- **R47-1 : tenue.** Binaire construit `da50a7cc…`, 21 paquets de tests Go réussis.
- **R47-2 : tenue.** 43 fermetures égales sur 43, SPDX 68 sans faute sur 68, CycloneDX 90 valides sur 90, 222 PURL rpm égales à Hermeto, apt (162 paquets) et dnf (222) installent hors réseau. Mêmes témoins OK et KO qu'au rejeu 46 ; le seul KO, `X5 KO pnpm-redirige`, y était déjà.
- **R47-3 : tenue, avec deux précisions.** Les refus nommés par module touchent aussi B6, B7, MT-faux et MT-sans de gomod et de yarn 2+, que la prédiction ne citait pas : même code, même cause, seul le premier paquet cité change. Trois refus de cales citent un chemin de mise plus récent (2026.12.16 au lieu de 2026.12.14).
- **R47-4 : tenue.** Aucun refus nouveau sur un projet sain.
- **Une valeur hors plage, rejouée seule** : MT-403 pnpm sert 14 archives avant le 403, contre 67 à 507 aux rejeux 35 à 46. Huit passages par binaire ([reprise](resultats/rejeu-47-reprise-mt403-pnpm.txt)) : 57 à 506 avec le nouveau, 16 à 453 avec l'ancien. pnpm demande ses archives dans un ordre qui change ; chaque passage refuse, code 5, avec les 523 mêmes lignes. Les plages connues étaient donc trop étroites.
- **Autres aléas, tous dans leurs plages** : 58 connexions 443, MT-403 du client (0, 0 et 14), MT-sans pnpm (2), `pnpm-altere` (510), PW4b, sorties distinctes de l'oracle, fichier partiel et paquet cité par Hermeto.

**Binaire en vigueur depuis le 2026-12-27T11:40:15Z : `da50a7cc3077ff8606faff275c2b1a2b52175a098db8ce49cbf57499797889f9`**, à la place de `a1f65bbb…`. Copie : `~/.cache/supply-chain-argo-l3/remplacant-go/en-vigueur/closure-da50a7cc` (l'ancien reste à côté). Hermeto 0.64.0 reste en service.

**Reste ouvert** : l'image publiée et les tâches signées portent toujours `a1f65bbb…`, donc les dix-sept défauts. `banc/image_prefetch.sh` et les bancs du pod citent encore cette somme : à changer avec la prochaine image. N-mutations reste non tenu.

**Complément après relecture (2026-12-27T11:43:26Z), écrit après la mesure :**

- **Refus nommés par module, lus dans les journaux complets** : dans B6, B7, MT-faux et MT-sans (gomod et yarn 2+), le paquet refusé garde sa propre ligne avec la raison, et ses modules s'y ajoutent (662 lignes pour traefik, 42 pour yq).
- **MT-403 pnpm** : aucun des deux binaires n'a reproduit la valeur 14 (minimum 16 avec l'ancien, 57 avec le nouveau). L'attribuer à l'ordre des demandes de pnpm reste une conclusion, pas une mesure. La reprise a tourné VM allumées, le rejeu VM éteintes.
- **Durée** : 60 min 36 s, dans la plage des rejeux 38 à 46 (59 à 84 min).
