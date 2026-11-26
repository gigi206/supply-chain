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

## Résultat (note de 2026-11-26T15:36:02Z)

Accord du propriétaire, verbatim, sur « J'autorise le téléchargement du seul fichier .asc de go1.26.11 ? » : « J'autorise ».
Passage unique : [journal](asc-emetteur.log), 15:35:28Z, dépôt `a7ff6777`.

| N° | Mesuré |
|---|---|
| A1 | tenu : HTTP 200 (dl.google.com), 833 octets, sha256 `4ac6cc78…`, armure « BEGIN PGP SIGNATURE » |
| A2 | tenu : une signature v4, classe 0x00 (binaire), RSA (algo 1), **SHA-256** (algo 8), créée le 2026-11-05 ; émetteur **`0E225917414670F4442C250DFD533C07C264648F`** |
| A3 | non tranché, comme prévu : la clé n'est pas encore lue. Second temps préparé : [prédictions](asc-cle-predictions.md) |

La signature est datée du 05/11, cinq jours avant la publication de go1.26.11 (10/11, page des releases) : lu, sans
conséquence tirée.
