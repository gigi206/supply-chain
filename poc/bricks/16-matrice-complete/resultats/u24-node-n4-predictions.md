# Brique 16, Ubuntu 24.04 : N4, archive de Node amont dans Zot (prédictions, à sec)

Écrit le 11/12/2026, à partir de 10:37:05Z (`date -u`), après la forme « A (Reco.) » (réponse à 10:09:05Z, [question](u24-node-forme-question.md)). **Lecture locale seulement** : ni Zot, ni VM, ni `kubectl`, ni Grafana, aucune requête. Le script n'est **pas** écrit : il le sera après l'accord, puis commité et relu avant tout lancement.

## Ce que publie N4

- **Archive** : `node-v26.15.0-linux-x64.tar.xz` du cache de N3 (`~/.cache/supply-chain-poc/16/u24-node-n3/`), 34 798 980 octets, sha256 `8cca2e7a67e8e7d2…` ([journal de lecture de N3](u24-node-n3-lecture.log), ligne 13). Le script ne recopie pas la somme : il la lit dans le texte de `SHASUMS256.txt.asc` vérifié par `gpgv` (clé `5BE8A3F6…B168D356`, trousseau de N1), comme N3.
- **Où** : dépôt `entrees/builders/node`, tag `v26.15.0`. Type d'artefact `application/vnd.supply-chain.node-archive.v1`, couche `application/vnd.supply-chain.node-archive.v1.tar+xz`, annotation `org.opencontainers.image.created` fixe (`1970-01-01T00:00:00Z`). C'est le calque d'`entree-go.sh` (07d), où Go est en `…go-archive.v1.tar+gzip`.
- **Qui écrit** : le compte `poc-ecriture`, par l'hôte, avec l'adresse et la CA de `08-trust-plane/commun.sh` (aucune IP littérale dans le nouveau script). Droits lus dans la configuration **versionnée** de Zot (`stockage/zot.json`) : aucun motif propre à `entrees/`, qui relève donc de `**`, où `poc-ecriture` lit, crée et met à jour, et où l'anonyme lit. La configuration **en service** n'est pas relue (elle est sur sc-stockage).
- **Rien de plus** : pas de `SHASUMS256.txt.asc` dans Zot, pas de signature cosign de l'artefact, comme pour Go. La confiance repose sur la somme signée de l'amont, revérifiée avant la poussée, puis sur le sha256 épinglé que `construire-builder` revérifiera en N5.

## Étapes prévues

| Étape | Accord | Ce qu'elle fait |
|---|---|---|
| `local` | aucun (hôte seul, sans réseau, rejouable) | `gpgv` rejoué sur `SHASUMS256.txt.asc` ; sha256 de l'archive égal à la ligne vérifiée ; témoin négatif (copie à un octet inversé, refusée) ; deux poussées dans deux layouts OCI locaux neufs ; lecture du manifeste |
| `publier` | **nommé** | lecture anonyme du tag avant écriture ; deux poussées dans le vrai Zot ; tirage par digest dans un dossier vide ; copie d'authentification effacée à la sortie, même en cas d'échec |
| `grafana` | **nommé** (même accord) | au moins 5 min après la fin de `publier` : compte, par l'auditeur, des lignes d'audit de Zot qui citent `entrees/builders/node` et `poc-ecriture` dans la fenêtre du journal de `publier` (± 60 s). Comptes seulement, jamais le corps |

Pas de banc séparé : `local` exerce l'archive, `oras` et le manifeste sans réseau, mais **pas** le chemin de `publier` (authentification, CA, registre distant). Un échec de `publier` s'arrête sans reprise ; toute reprise se demande.

Dossier de travail : `~/.cache/supply-chain-poc/16/u24-node-n4/` (layouts `l1`, `l2`, dossier de tirage, copie d'authentification en 0600). Journaux : `resultats/u24-node-n4-<étape>.log`, chemins personnels filtrés, lignes à motif jeton masquées.

## Prédictions

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| Q1 | local | statut de `gpgv` sur `SHASUMS256.txt.asc` | unique, `VALIDSIG 5BE8A3F6C8A5C01D106C0AD820B1A390B168D356` |
| Q2 | local | sha256 de l'archive contre la ligne vérifiée ; préfixe contre le journal de N3 ; taille | égaux ; `8cca2e7a67e8e7d2` ; 34 798 980 octets |
| Q3 | local | témoin négatif | refusé (sha256 différent, même taille) |
| Q4 | local | deux layouts locaux | même digest de manifeste ; ce digest **n'est pas prédit** : il devient la prédiction de Q6 |
| Q5 | local | manifeste | une seule couche ; digest de la couche = `sha256:` + somme de Q2 (fichier poussé tel quel) ; type `…node-archive.v1.tar+xz` ; titre `node-v26.15.0-linux-x64.tar.xz` ; type d'artefact `…node-archive.v1` |
| Q6 | publier | lecture anonyme de `entrees/builders/node:v26.15.0` avant écriture | absent (jamais publié) ; s'il existe, arrêt sans écrire |
| Q7 | publier | deux poussées | même digest, égal au digest de Q4 |
| Q8 | publier | tirage par digest dans un dossier vide | archive égale (sha256 de Q2) ; copie d'authentification absente après la sortie |
| Q9 | grafana | lignes d'audit de Zot (`{noeud="sc-stockage", source="audit-zot"}`, filtrées sur `entrees/builders/node` et `poc-ecriture`) | au moins une ligne dans la fenêtre |

Le sélecteur de Q9 est repris de RV-41 de bookworm ([`d12-rv-porte.sh`](../d12-rv-porte.sh)), tenu le 10/12 pour `poc-replay`.

## Ce qui n'est pas mesuré avant l'accord

- **État de sc-stockage et de Zot** : non lus (lire la VM ou Zot demande un accord). L'incident du 09/12 (bail DHCP) a été réparé par un redémarrage ; rien n'a été relu depuis la clôture de bookworm le 10/12. Si Zot ne répond pas, `publier` s'arrête en Q6 sans rien écrire.
- **Configuration de Zot en service** : seule la copie versionnée est lue.
- **`xz` dans l'image de `construire-builder`** : N5, comme le dit la question de la forme.
- **Rejeu de zéro** : `rejeu-bloc.sh` republie l'archive de Go ; celle de Node n'y entre pas dans N4. Elle y entrera avec la cible noble, si la 16 entre au rejeu.

## Effets laissés

- **Définitif** : l'artefact et le tag `v26.15.0` sous `entrees/builders/node` dans le vrai Zot. `poc-ecriture` n'a pas le droit de supprimer.
- `~/.cache/supply-chain-poc/16/u24-node-n4/` (layouts locaux), hors git.
- Le cache de N3 (`16/u24-node-n3/`, archive comprise) reste en place. Son effacement sera proposé après N4, et annoncé avant d'être fait.

## Accord et budget

- **Accord nommé** : écriture définitive dans Zot (`entrees/builders/node:v26.15.0`, compte `poc-ecriture`), lectures de Zot (Q6, Q8), compte Grafana par l'auditeur (Q9), lancement des trois étapes après commit et relecture du script. Ni VM, ni `kubectl`, ni sudo, ni requête externe, ni signature.
- **Budget** : dans la 16 (réponse « Dans la 16 (Reco.) » du 11/12, 09:41:20Z, pour N3). Le cadrage estimait N1 à N4 à environ 4 h de session, **sans appui mesuré**. La borne calendaire de la 16 vaut **156,6 h** au 11/12 10:37:05Z (depuis le 2026-12-04T22:00:45Z, première ligne du chrono), nuits et pauses comprises : c'est un majorant, face au seuil des 2× de 320 h. Comme l'a écrit N3, cette borne dépassera les 4 pw (160 h) de l'estimation vers 14:00:45Z le 11/12, par le seul calendrier.

## Relectures

- Aucune à ce stade.
