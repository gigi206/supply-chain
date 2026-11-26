# Signature `.asc` de go1.26.11, second temps : clé et vérification, prédictions (2026-11-26T15:36:02Z)

Script : [asc-cle.sh](../asc-cle.sh). Accord de téléchargement à demander : deux fichiers de clé publique, aucun binaire.
Sources : keys.openpgp.org (par empreinte) et la clé des paquets Linux de Google (dl.google.com/linux/linux_signing_key.pub).
L'archive vérifiée est celle de la 07c (`9849f4e0…`), non retéléchargée. Trousseau à part.

| N° | Mesure | Prédiction |
|---|---|---|
| K1 | keys.openpgp.org | non tranché : la clé peut y être, avec ou sans identité vérifiée (le serveur ne publie que des identités confirmées) |
| K2 | clé Linux de Google | **hypothèse** : l'empreinte `0E225917…C264648F` y est, en sous-clé de signature ; non tranché |
| K3 | gpgv sur l'archive | GOODSIG et VALIDSIG avec la clé trouvée, si K1 ou K2 tient |

Critère : la signature n'est dite « vérifiée » que si gpgv rend VALIDSIG avec une clé tirée d'une source qui la rattache à
Google ou à l'équipe Go. Une clé trouvée sans identité rattachée donne « signature valide, clé non attribuée ». go.dev ne
nomme pas la clé : ce rattachement restera une lecture de la source, pas une preuve de l'équipe Go.

## Résultat (note de 2026-11-26T15:36:54Z)

Accord du propriétaire, verbatim, sur « J'autorise le téléchargement des 2 clés publiques pour vérifier le .asc ? » :
« J'autorise ». Passage unique : [journal](asc-cle.log), 15:36:30Z, dépôt `2ccafd69`.

| N° | Mesuré |
|---|---|
| K1 | keys.openpgp.org répond (HTTP 200, 26 351 octets) avec la clé primaire `7721F63BD38B4796`, **sans identité** ; gpg la refuse (« contains no user ID ») ; la sous-clé n'est donc pas lue par cette source |
| K2 | **tenu** : la clé Linux de Google (HTTP 200, 19 640 octets, sha256 `54dea5f6…`) est la primaire `EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796`, identité « Google Inc. (Linux Packages Signing Authority) », créée le 2016-04-12 ; **`0E225917…C264648F` en est une sous-clé RSA**, créée le 2025-01-07, qui expire le 2028-01-07 (8 sous-clés en rotation depuis 2016) |
| K3 | **tenu** avec la clé de Google : `gpgv` code 0, GOODSIG et VALIDSIG `0E225917414670F4442C250DFD533C07C264648F` sur l'archive `9849f4e0…` de la 07c |

Selon le critère : **signature vérifiée**, par une clé que Google publie pour ses paquets Linux. Les deux sources s'accordent
sur la primaire (`…7721F63BD38B4796`). Limites : go.dev ne nomme pas cette clé, le rattachement à l'équipe Go reste une
lecture (même éditeur, mêmes serveurs `dl.google.com`) ; la clé est un trousseau d'entreprise partagé avec d'autres
produits Google ; aucune provenance (in-toto, SLSA) n'accompagne l'archive. La vérification vaut aussi pour l'archive de
l'image `f5e6bcb0` en service (07c).
