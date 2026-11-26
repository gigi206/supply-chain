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
