# Moderniser closure : Go 1.27.3 et ligne `go 1.27`

Écrit le 2026-12-23T09:27:52Z, **avant le changement de `go.mod`**. Décision du propriétaire, en réponse à l'essai d'image
([cadrage-image-prefetch.md](cadrage-image-prefetch.md)) : **« Moderniser closure »**, c'est-à-dire l'adopter compilé par Go 1.27.3, avec la ligne
`go` relevée, au prix d'un rejeu complet.

## Pourquoi la ligne `go`

Elle fixe les réglages par défaut embarqués dans le binaire, quel que soit le compilateur. Relevé `go version -m`, Go 1.27.3, à sec :

| Ligne `go` | Anciens réglages gardés |
|---|---|
| 1.24 (en vigueur) | 11, dont `tlssha1=1` et `tlssecpmlkem=0` |
| 1.25 | 6 |
| 1.26 | 2 |
| **1.27** | **aucun** |

**Mesuré avant le changement** (`banc/tls_sha1.sh`, `resultats/tls-sha1-avant.txt`) : face à un serveur qui ne signe sa négociation TLS 1.2
qu'en SHA-1, `e282a404` (Go 1.24.7, en vigueur) et `b338360d` (Go 1.27.3, ligne 1.24) téléchargent tous deux, code 0. Le recul est donc réel.

## Ce qui change

- `go.mod` : `go 1.27`. Pas `1.27.3` : la ligne dit la version minimale du langage, la chaîne exacte est celle du banc.
- Test `TestNoOldDefaults` (`cmd/closure`) : aucun ancien réglage embarqué. Il échoue en `go 1.24`, vérifié.
- Bancs qui compilent closure : une seule chaîne, `banc/go_closure.sh`. Go 1.24.7 ne sait plus compiler le module ; il ne sert plus qu'à
  sample-app.
- Restes groupés : commentaire périmé sur uv (`internal/hermeto/input.go`), second mandataire laissé en vie par `konflux_mandataire.sh`.

Aucune ligne de code de l'outil ne change, commentaire mis à part.

## Prédictions

| N° | Prédiction |
|---|---|
| MO-1 | Binaire identique sur deux compilations, sans `DefaultGODEBUG`. Les 19 paquets de tests passent, le nouveau test compris (20 avec `cmd/closure`). |
| MO-2 | Le nouveau binaire refuse le serveur en SHA-1 (échec de la négociation, aucun sdist) et accepte le même en SHA-256. |
| MO-3 | Rejeu 43 : mêmes bilans que le rejeu 42 complété, aux aléas connus près. Aucun vrai registre ne dépend de SHA-1. |
| MO-4 | Image refaite avec ce binaire : même digest sur deux constructions, et mêmes arbres que l'essai (`328fd55e` pour sample-app, `5d6a7ca0` pour npm-chalk). |

**Risque lu** : `urlstrictcolons` refuse désormais une adresse `http(s)` à plusieurs deux-points dans l'hôte. closure ne passe par
`net/url` que pour des mandataires, des dépôts Maven, des références yarn et ses propres demandes ; le rejeu le couvre.

**Disque** : le rejeu demande 80 Go libres (72 au départ). Quatre dossiers de bancs du 4 décembre sont effacés avant (`final`, `reel`,
`final-temoins-suite`, `final-temoins-suite-2`) : sorties de `diff_fermetures` et de `temoins_suite`, lues par aucun script, journaux dans
`resultats/`. Deux autres (`temoins-suite-1`, `anglais-temoins-suite`) sont gardés, faute de journal à leur nom.

## Résultats

| N° | Issue | Mesure |
|---|---|---|
| MO-1 | **tenue** | `8b5cb91bbc208eff92b49aeff19fad83e61d5f45b2b2c4652c8e1a8b7af44759` sur deux compilations, aucun `DefaultGODEBUG`, 20 paquets de tests. |
| MO-2 | **tenue** | Serveur en SHA-1 : code 5, `tls: handshake failure`, aucune demande servie. Le même en SHA-256 : code 0, 2 sdists (`resultats/tls-sha1-apres.txt`). |
| MO-3 | **tenue** | Rejeu 43 (09:34:01Z à 10:33:41Z, 59 min 40 s) : mêmes bilans que le rejeu 41, écarts restants expliqués ci-dessous. |
| MO-4 | **tenue** | Image `sha256:d660ee00…` deux fois, 221 Mo ; arbres `328fd55e` et `5d6a7ca0` (`resultats/modernisation-image.txt`). |

**Lecture du rejeu 43**, face au rejeu 41 (`banc/rejeux_compare.sh`) :
- **attendu** : empreinte du binaire, ligne du compilateur, 20 paquets de tests au lieu de 19 ;
- **YF0 et generic étendu**, faussés au rejeu 42 par le disque plein : égaux au rejeu 41 ;
- **aléas** : PW10 comme aux rejeux 36, 37, 40 et 42 ; PW4b nomme une autre roue, mêmes comptes ; MT-403 dans la distribution
  mesurée ; nombre de demandes de pnpm ; ordre des messages de yarn ;
- **Hermeto, pas closure** : `fichier-dossier`, `devlib` ou `prodlib` nommé en premier (alternait déjà) ;
- **prototype figé `fermer.py`, pas closure** : sorties C13 de l'oracle (voir « Valeurs hors plage ») ;
- **yarn seul, sans closure** : 1104 connexions au lieu de 1200, déjà vu ;
- **hôte et banc** : version de mise, commits et chemins temporaires.

**Bancs retouchés** : la ligne `X5 redirige-absolue` est inchangée, et aucun mandataire n'est resté en vie après le rejeu.

**Disque** : 82 890 Mo libres au départ, 23 514 au plus bas. Un rejeu prend donc environ 60 Go ; la garde à 80 Go convient.

## Valeurs hors plage, à rejouer seules

Relevé des rejeux 36 à 42, fait **après** le premier commit de ce verdict : trois valeurs du rejeu 43, classées « aléas », sortent de leur plage.

| Valeur | Rejeux 36 à 42 | Rejeu 43 |
|---|---|---|
| MT-403 pnpm, demandes servies (200) | 73 à 507 | 67 |
| X5 pnpm-altere, demandes servies (200) | 501 à 517 | 523 |
| C13 `meme-contenu`, sorties distinctes de l'oracle sur 4 passages | 1 ou 2 | 3 |

**Critère, écrit avant la mesure** (`banc/pnpm_mandataire_repete.sh`, 12 fois par binaire, `e282a404` et `8b5cb91b` en alternance ; `c13_ordre.sh`, 12
passages) : l'écart est un aléa si le code et l'absence de `bom.json` sont les mêmes à chaque passage, si les plages des deux binaires se
recouvrent, et si closure rend une seule sortie par cas C13. Une plage du nouveau binaire disjointe de l'ancienne ferait retirer « tenue » à MO-3.
L'oracle de C13 est `fermer.py`, le prototype Python figé : closure n'y intervient pas.

**Mesuré** (`resultats/modernisation-hors-plage.txt`, 10:37:07Z à 10:43:23Z) : **critère tenu, MO-3 reste tenue.**

| Cas, 12 passages par binaire | `e282a404` | `8b5cb91b` | Code, `bom.json` |
|---|---|---|---|
| MT-403 pnpm | 45 à 456 | 117 à 495 | 5, absent, partout |
| X5 pnpm-altere | 506 à 523 | 504 à 523 | 5, absent, partout |

- L'ancien binaire atteint 523 et descend sous 67 : la plage connue était trop étroite, le compilateur n'y est pour rien.
- C13 : closure rend une seule sortie par cas sur 12 passages.
- **Non reproduit** : la troisième sortie de l'oracle, où il ne garde que le purl de yarnpkg, vue deux fois au rejeu 43 et jamais ailleurs
  (rejeux 36 à 42, puis 12 passages). C'est un défaut du prototype figé, de cause non établie ; il ne touche pas closure.

**Scripts retouchés que le rejeu ne lance pas** (`nexus_capture_pip.sh`, `pip_essai.sh`, `pnpm_essai.sh`, `uv_binaire2.sh`) : leur étape de
compilation, jouée seule, rend `8b5cb91b…` dans les quatre. Le reste de ces scripts n'est pas rejoué.

## Effet

**Binaire en vigueur : `8b5cb91b…`, compilé par Go 1.27.3, `go.mod` en `go 1.27`.** Il remplace `e282a404…` (Go 1.24.7).

**Prix et limites** :
- closure refuse maintenant un registre ou un mandataire dont le TLS 1.2 ne signe qu'en SHA-1. Aucun de ceux du rejeu n'est dans ce cas ; un
  serveur interne ancien le serait ;
- il faut Go 1.27 pour le compiler ;
- Go 1.27.3 n'est pas le dernier correctif : go.dev proposait 1.27.5 au relevé du 22 décembre. À choisir au moment de signer ;
- ni le vrai Nexus ni le cluster n'ont été rejoués avec ce binaire.
