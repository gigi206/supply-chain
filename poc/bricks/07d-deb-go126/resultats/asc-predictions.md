# Signature `.asc` de go1.26.11, premier temps : émetteur, prédictions (2026-11-26T14:48:04Z)

Condition 2 de la direction Go amont. Passage unique, sur accord de téléchargement à demander (un fichier `.asc`, quelques
centaines d'octets, depuis dl.google.com). Script : [asc-emetteur.sh](../asc-emetteur.sh) ; trousseau vide et à part.

| N° | Mesure | Prédiction |
|---|---|---|
| A1 | téléchargement | HTTP 200 (le HEAD du relevé de santé rendait 200), armure « BEGIN PGP SIGNATURE » |
| A2 | paquet de signature | une signature détachée, empreinte de l'émetteur lisible ; algorithme de hachage SHA-256 ou plus fort : non tranché |
| A3 | identité de la clé | non tranché : go.dev ne la nomme pas. Elle sera cherchée au second temps, sur nouvel accord |

Critère : sans empreinte d'émetteur lisible, la condition 2 est notée « non vérifiable par .asc » et la vérification
reste celle de la 07c (sha256 publié par go.dev, recoupé avec sum.golang.org).
