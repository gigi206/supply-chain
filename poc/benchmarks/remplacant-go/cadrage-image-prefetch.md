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

**Ajoutée après IP-4 à IP-8, avant sa mesure** : IP-9, la façade (`closure hermeto fetch-deps`, la ligne de commande de la tâche en
service) réussit dans l'image pour sample-app et y donne les mêmes fichiers que sur l'hôte.

Un passage de plus sur l'hôte, avec le node et le git de Nix, sépare en cas d'écart l'effet des versions de celui de l'image.

**Aléas connus du rejeu** : PW4b, PW10, témoins pnpm, MT-403 du porteur pip, connexions 443 de yarn, doublons generic de l'oracle,
`fichier-dossier` côté Hermeto. Un aléa qui tombe est rejoué seul avant de conclure.

**Limite connue** : `go.mod` garde `go 1.24` ; les réglages `GODEBUG` retenus par Go 1.27.3 sont relevés dans le binaire.

## Résultats

Journaux : `resultats/image-prefetch-*.txt`. Heures relevées par le script.

| N° | Issue | Mesure |
|---|---|---|
| IP-1 | **tenue** | npm 10.9.7 avec node 22.22.2, admis par closure. |
| IP-2 | **tenue, deux bancs rejoués** | Deux compilations identiques : `b338360d4fd83ee0…`. Rejeu 42 complet avec ce binaire (08:10:28Z à 09:13:21Z) : mêmes bilans que le rejeu 41, écarts restants expliqués. Deux bancs faussés par un disque plein, rejoués seuls et égaux (voir plus bas). |
| IP-3 | **tenue** | `sha256:e407e5859fc5d4a821245372e708dfd08d815d636786091399f0aa9970143d37` deux fois ; archive de 221 Mo (198 pour l'image en service). |
| IP-4 | **tenue au passage 2** | 7 fichiers identiques, SBOM et `closure.json` compris, entre l'image, l'hôte, et l'hôte avec node et git de Nix. |
| IP-5 | **tenue au passage 2** | 14 fichiers identiques pour `npm-chalk`. git trouve les autorités sans variable, et git 2.51.2 donne les mêmes archives que celui de l'hôte. |
| IP-6 | **tenue** | Un octet ajouté : la comparaison nomme le fichier changé. |
| IP-7 | **tenue** | Code 2 dans les trois cas : `EAI_AGAIN` sans réseau, `git missing: /usr/bin/git`, `node not found in PATH`. |
| IP-8 | **tenue** | sample-app admis, `npm-chalk` refusé (code 1). |
| IP-9 | **en partie fausse** | La façade réussit dans l'image (code 0). 8 fichiers sur 9 sont identiques ; `.build-config.json` diffère par le seul chemin absolu des sources (`abspath`), et devient identique une fois ce chemin neutralisé. Ma prédiction oubliait ce champ. |

**Passage 1 de IP-4 et IP-5 : écart, dû au banc.** Les deux SBOM différaient, même entre les deux passages sur l'hôte ; `deps/` et
`closure.json` étaient identiques. closure donne au composant racine le nom du dossier des sources, et le banc nommait ces dossiers
différemment. Au passage 2, ils s'appellent tous `depot`, comme dans la tâche.

**Rejeu 42, lecture de IP-2** (`banc/rejeux_compare.sh`, dates, dossiers et empreinte neutralisés) :
- **Disque plein pendant le rejeu.** Il a écrit 60 Go, l'image 10, pour 75 Go libres au départ, non contrôlés avant le lancement. Deux
  bancs portent l'erreur « no space left » : `yarn_projet` (YF0 refusé) et `generic_etendu` (deux cas illisibles).
- **Reprise de ces deux bancs seuls** (09:14:45Z à 09:15:23Z, même binaire) : toutes leurs lignes sont dans le rejeu 41, sauf celle qui
  affiche l'empreinte du binaire.
- **Aléas** : PW4b et PW10 au même résultat que les rejeux 36, 37 et 40.
- **MT-403 (porteur pip) : 0 refus « après le 403 »**, valeur jamais vue aux rejeux 39 à 41. Cas rejoué seul 12 fois par binaire
  (`banc/mt403_client_repete.sh`) : elle sort 2 fois sur 12 avec `b338360d` (Go 1.27.3) et 2 fois sur 12 avec `e282a404` (Go 1.24.7). C'est une
  course entre téléchargements, pas un effet du binaire ni du disque.
- **Compte de connexions 1104 au lieu de 1200** : le banc `yarn_registre.sh` lance yarn seul, sans closure ; la valeur figure aussi aux rejeux
  35 et 36.
- **Autres différences** : commits et chemins propres au banc, version de mise de l'hôte (2026.12.10 puis 2026.12.14).
- **Limite** : le relevé des annotations (`c2_annotations.sh`) a tourné avant la reprise ; il n'a pas vu le SBOM de YF0 rejoué.
- `X5 KO pnpm-redirige` figure à l'identique au rejeu 41.
- `rejeu_final.sh` refuse maintenant de partir sous 80 Go libres.

### Constats

1. **Nom du composant racine.** Dans la tâche en service, les sources sont toujours clonées dans `/tmp/depot`. Avec `closure fetch`, le SBOM de
   chaque projet aurait donc `depot` pour racine. À régler dans la tâche (nom du dossier) si closure y entre.
2. **Réglages TLS anciens malgré Go 1.27.3.** `go.mod` reste à `go 1.24` ; le binaire porte `tlssha1=1` et `tlssecpmlkem=0` (relevé
   `go version -m`). `tlssha1=1` est la valeur d'avant Go 1.25 (`internal/godebugs/table.go`) et admet encore SHA-1 dans la
   négociation. Ce n'est pas un recul face au binaire en vigueur (Go 1.24.7, d'avant ce changement). Mais changer de compilateur ne suffit
   pas : il faut aussi relever la ligne `go`, ce qui demande un nouveau rejeu.
3. **`prefetch.sh image` (brique 03) devrait échouer sur l'hôte actuel** (déduit, non lancé). Sa ligne 87 emploie `cp -a --parents` avec
   un chemin absolu. Le `cp` d'uutils 0.12.0, posé par la mise à jour du 15 décembre, prend alors la source pour destination et
   s'arrête (reproduit à part). Le banc passe par un chemin relatif. La brique 03 n'est pas modifiée.
4. **Aucun `/usr/bin` dans l'image** : sans conséquence pour gomod et npm, `CLOSURE_GIT` étant posé.

### Ce que l'essai ne couvre pas

- Le cluster : pas de pod, pas de Kata, pas de politique réseau, pas d'autorité privée montée.
- Les autres types : ni leurs binaires ni leurs portes ne sont dans l'image.
- La santé des versions : le dernier correctif de Go, node et git reste à choisir au moment de signer.

## Bilan

L'essai A1, B1 et C1 est concluant **sur l'hôte**. L'image se construit à l'identique, et closure y donne les mêmes fermetures que hors de
l'image, pour gomod et npm. Q7 reste ouverte et l'ADR 0009 reste Proposé. Le binaire en vigueur ne change pas (`e282a404…`) :
`b338360d…` est prêt et rejoué, à adopter sur décision, de préférence avec la ligne `go` relevée.
