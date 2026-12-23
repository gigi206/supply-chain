# Essai d'image de prefetch pour closure (A1, B1, C1)

Écrit le 2026-12-23T08:10:13Z, **avant toute mesure**. Accord du propriétaire : « 1 » (lancer l'essai, téléchargement de node 22.22.2 et de ses
dépendances dans le magasin Nix compris), en réponse à [bilan-image-prefetch.md](bilan-image-prefetch.md), section 7.

L'essai ne tranche pas Q7. Il reste sur l'hôte : ni cluster, ni Zot, ni liste revue, ni signature. L'outil n'est pas modifié,
et le binaire en vigueur reste `e282a404…` (Go 1.24.7).

## Ce qui est construit

- **Image** : [banc/image-prefetch/Dockerfile](banc/image-prefetch/Dockerfile), même forme que l'image en service (aucune base, aucun
  réseau pendant la construction, uid 65532, `HOME=/tmp`).
- **Contenu** : closure, Go 1.27.3, node 22 avec son npm, git, python3 (contrôle du verrou npm de la tâche), autorités, busybox.
- **Go 1.27.3 et non 1.26.10** : c'est le go que closure lance déjà sur l'hôte. La comparaison ne porte ainsi que sur l'image.
- **Un seul binaire closure** : le même fichier passe le rejeu et entre dans l'image.
- **Script** : [banc/image_prefetch.sh](banc/image_prefetch.sh). `rejeu_final.sh` reçoit la variable `GO_OUTIL` ; sans elle, il compile toujours
  par Go 1.24.7. sample-app y reste construite en 1.24.7.

## Constats de lecture, avant mesure

- Téléchargement simulé : 10 chemins, 34,4 Mio (139,4 Mio dépliés).
- closure donne à git un environnement vidé, **sans `SSL_CERT_FILE`** (git.go:103). Dans l'image, git doit donc trouver seul les autorités.
- sample-app n'a pas de dépendance git, et le contrôle du verrou de la tâche en service les refuse. Le projet `npm-chalk` du banc est
  ajouté pour exercer `CLOSURE_GIT`, hors du chemin de service.

## Prédictions

Les quatre premières viennent du bilan ; IP-5 à IP-8 sont ajoutées ici.

| N° | Prédiction |
|---|---|
| IP-1 | Le npm livré avec node 22.22.2 est un npm 10. |
| IP-2 | closure compilé par Go 1.27.3 est identique sur deux compilations et passe le rejeu complet : mêmes bilans que le rejeu 41, aux aléas connus près. |
| IP-3 | L'image a le même digest sur deux constructions sans cache. |
| IP-4 | Pour sample-app, la fermeture faite dans l'image (racine en lecture seule, sans privilège) est identique, fichier par fichier, à celle de l'hôte, SBOM et `closure.json` compris, à `SOURCE_DATE_EPOCH=0`. |
| IP-5 | Même égalité pour `npm-chalk`, dont les dépendances git passent par le git de l'image. Moins sûre : autorités trouvées sans variable, et archives git produites par deux versions de git. |
| IP-6 | Témoin : un octet ajouté à un fichier fait échouer la comparaison. |
| IP-7 | Témoins de refus : sans réseau, sans `CLOSURE_GIT` (npm-chalk) et sans node, closure sort en erreur ; les deux derniers nomment le binaire manquant. |
| IP-8 | Le contrôle du verrou de la tâche en service, extrait tel quel, admet sample-app et refuse `npm-chalk`. |

Un passage de plus sur l'hôte, avec le node et le git de Nix, sépare en cas d'écart l'effet des versions de celui de l'image.

**Aléas connus du rejeu** : PW4b, PW10, témoins pnpm, MT-403 du porteur pip, connexions 443 de yarn, doublons generic de l'oracle,
`fichier-dossier` côté Hermeto. Un aléa qui tombe est rejoué seul avant de conclure.

**Limite connue** : `go.mod` garde `go 1.24` ; les réglages `GODEBUG` retenus par Go 1.27.3 sont relevés dans le binaire.
