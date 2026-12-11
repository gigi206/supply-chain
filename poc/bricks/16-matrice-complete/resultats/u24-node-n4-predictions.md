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
| `local` | aucun (hôte seul, sans réseau, rejouable) | `gpgv` rejoué sur `SHASUMS256.txt.asc` ; sha256 de l'archive égal à la ligne vérifiée ; témoin négatif (copie à un octet inversé, refusée) ; deux poussées dans deux layouts OCI locaux ; lecture du manifeste. Chaque passage écrit dans un sous-dossier neuf `local.XXXXXX` : rien n'est effacé d'un passage à l'autre |
| `publier` | **nommé** | nouvelle vérification de l'archive (`gpgv` rejoué, copie vérifiée dans un sous-dossier neuf `publier.XXXXXX`) ; lecture anonyme du tag avant écriture ; deux poussées dans le vrai Zot ; tirage par digest dans un dossier vide ; copie d'authentification effacée à la sortie, même en cas d'échec. Le digest attendu est lu dans le journal de `local`, jamais recopié. Le journal porte une ligne de début et une ligne `# fin` datées, écrite même en cas d'échec (elle borne la fenêtre de `grafana`) |
| `grafana` | **nommé** (même accord) | au moins 5 min après la fin de `publier` : compte, par l'auditeur, des lignes d'audit de Zot qui citent `entrees/builders/node` et `poc-ecriture` dans la fenêtre du journal de `publier` (± 60 s). Comptes seulement, jamais le corps |

Pas de banc séparé : `local` exerce l'archive, `oras` et le manifeste sans réseau, mais **pas** le chemin de `publier` (authentification, CA, registre distant). Un échec de `publier` s'arrête sans reprise ; toute reprise se demande.

Dossier de travail : `~/.cache/supply-chain-poc/16/u24-node-n4/` (passages `local.XXXXXX` avec leurs layouts `l1` et `l2`, dossier de tirage `tire.XXXXXX`, copie d'authentification en 0600 effacée à la sortie). Journaux : `resultats/u24-node-n4-<étape>.log`, chemins personnels filtrés, lignes à motif jeton masquées.

## Prédictions

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| Q1 | local | statut de `gpgv` sur `SHASUMS256.txt.asc` | unique, `VALIDSIG 5BE8A3F6C8A5C01D106C0AD820B1A390B168D356` |
| Q2 | local | sha256 de l'archive contre la ligne vérifiée ; préfixe contre le journal de N3 ; taille | égaux ; `8cca2e7a67e8e7d2` ; 34 798 980 octets |
| Q3 | local | témoin négatif | refusé (sha256 différent, même taille) |
| Q4 | local | deux layouts locaux | même digest de manifeste ; ce digest **n'est pas prédit** : il devient la prédiction de Q6 |
| Q5 | local | manifeste | une seule couche ; digest de la couche = `sha256:` + somme de Q2 (fichier poussé tel quel) ; type `…node-archive.v1.tar+xz` ; titre `node-v26.15.0-linux-x64.tar.xz` ; type d'artefact `…node-archive.v1` |
| Q6 | publier | code HTTP de `GET /v2/entrees/builders/node/manifests/v26.15.0`, sans identifiants | **404** (jamais publié). **200** : le tag existe, arrêt sans écrire. **Tout autre code** (000 injoignable, 401, erreur TLS, 5xx) : arrêt sans écrire, jamais lu comme « absent ». Le code 404 pour un dépôt inconnu sous `anonymousPolicy: read` n'est pas mesuré : un autre code arrête à tort, sans danger |
| Q7 | publier | deux poussées | même digest, égal au digest de Q4 |
| Q8 | publier | tirage par digest dans un dossier vide | archive égale (sha256 de Q2) ; copie d'authentification absente après la sortie |
| Q9 | grafana | lignes d'audit de Zot (`{noeud="sc-stockage", source="audit-zot"}`, filtrées sur `entrees/builders/node` et `poc-ecriture`) | au moins une ligne dans la fenêtre |

Le sélecteur de Q9 est repris de RV-41 de bookworm ([`d12-rv-porte.sh`](../d12-rv-porte.sh)), tenu le 10/12 pour `poc-replay`.

**Reprise** : après un échec en Q7 ou Q8, le tag peut exister, et Q6 arrêtera le passage suivant. Une reprise se demande. Elle n'admettrait le tag présent que si son digest (en-tête `Docker-Content-Digest`) est égal à celui de Q4.

## Commandes

Liste fermée : rien d'autre ne part vers le réseau.

- **`local`** (hôte, sans réseau) : `gpgv --homedir <passage>/gnupg-node --keyring <passage>/gnupg-node/node.gpg --output - --status-fd 3` sur `SHASUMS256.txt.asc` ; `sha256sum` ; copie à un octet inversé ; `oras push --oci-layout` deux fois (`mise exec`, oras 1.3.6) ; `jq` sur le manifeste.
- **`publier`** (vrai Zot, par l'hôte, adresse de `commun.sh`, CA `08/pki/ca-poc.crt`) :
  1. `curl -q -sS --proto '=https' --cacert <CA> -o /dev/null -D <entêtes> -w '%{http_code}'` sur `/v2/entrees/builders/node/manifests/v26.15.0`, avec l'en-tête `Accept` du manifeste OCI, sans identifiants, sans `-L` (Q6) ;
  2. `oras push` deux fois vers `entrees/builders/node:v26.15.0`, `--ca-file` et `--registry-config` sur la copie d'authentification de `poc-ecriture` en 0600 (Q7) ;
  3. `oras pull` par digest dans `tire.XXXXXX`, même configuration (Q8).
- **`grafana`** (lancé au moins 5 min après la ligne `# fin` de `publier` ; la garde refuse plus tôt sans écrire de journal) : un `curl -q -K -` vers le proxy Loki de Grafana, identifiants de l'auditeur passés par l'entrée standard, `query_range` avec `sum(count_over_time({noeud="sc-stockage", source="audit-zot"} |= "entrees/builders/node" |= "poc-ecriture" [<fenêtre>]))`. La fenêtre va du début à la fin du journal de `publier`, ± 60 s. Seul le compte est lu.
- **Effet définitif** : l'étape 2 de `publier`.

## Ce qui n'est pas mesuré avant l'accord

- **État de sc-stockage et de Zot** : non lus (lire la VM ou Zot demande un accord). L'incident du 09/12 (bail DHCP) a été réparé par un redémarrage ; rien n'a été relu depuis la clôture de bookworm le 10/12. Si Zot ne répond pas, `publier` s'arrête en Q6 sans rien écrire.
- **Configuration de Zot en service** : seule la copie versionnée est lue.
- **`xz` dans l'image de `construire-builder`** : **lu**, pas exécuté. `xz-utils` 5.8.1-1+deb13u1 figure dans la couche racine de la graine `sbuild-debian13@627a3614`, qui est l'image de la tâche ([`e0-paquets.log`](../auto-amorcage/e0-paquets.log), ligne 14, lu dans `var/lib/dpkg/status` le 05/12). L'amorce ne l'installe pas, mais elle met `liblzma5` en 5.8.1-1+deb13u2. Un `tar -xJf` dans le pod n'est pas mesuré : ce sera le pod d'essai de N5. La question de la forme disait « non mesuré » : c'était une lecture incomplète de ma part.
- **Rejeu de zéro** : `rejeu-bloc.sh` republie l'archive de Go ; celle de Node n'y entre pas dans N4. Elle y entrera avec la cible noble, si la 16 entre au rejeu.

## Effets laissés

- **Définitif** : l'artefact et le tag `v26.15.0` sous `entrees/builders/node` dans le vrai Zot. `poc-ecriture` n'a pas le droit de supprimer.
- `~/.cache/supply-chain-poc/16/u24-node-n4/`, hors git : passages `local.XXXXXX` (copie de l'archive, copie témoin et deux layouts, chacun d'environ 35 Mo), `publier.XXXXXX` (copie vérifiée, environ 35 Mo) et `tire.XXXXXX` (archive tirée).
- Le cache de N3 (`16/u24-node-n3/`, archive comprise) reste en place. Son effacement sera proposé après N4, et annoncé avant d'être fait.

## Accord et budget

- **Accord nommé** : écriture définitive dans Zot (`entrees/builders/node:v26.15.0`, compte `poc-ecriture`), lectures de Zot (Q6, Q8), compte Grafana par l'auditeur (Q9), lancement des trois étapes après commit et relecture du script. Ni VM, ni `kubectl`, ni sudo, ni requête externe, ni signature.
- **Budget** : dans la 16. La question de 09:38:53Z portait sur le chantier Node amont entier (« N1 à N5 ») ; réponse « Dans la 16 (Reco.) » à 09:41:20Z. Le cadrage estimait N1 à N4 à environ 4 h de session, **sans appui mesuré**. La borne calendaire de la 16 vaut **156,6 h** au 11/12 10:37:05Z (depuis le 2026-12-04T22:00:45Z, première ligne du chrono), nuits et pauses comprises : c'est un majorant, face au seuil des 2× de 320 h. Comme l'a écrit N3, cette borne dépassera les 4 pw (160 h) de l'estimation vers 14:00:45Z le 11/12, par le seul calendrier.

## Erratum (11/12, relecture du script)

- Section « Commandes », étape `grafana` : le script ne fait pas de `query_range`. Il envoie un POST sur `/api/ds/query` de Grafana, en requête instantanée sur la fenêtre, comme `d12-rv-porte.sh`. L'hôte, le compte de l'auditeur, l'expression et le seul compte lu sont inchangés. C'est un écart au texte de la liste montrée avec la question.

- Section « Effets laissés » : le cache de N3 n'est pas effacé après N4. Il est gardé jusqu'à N5, car deux scripts le lisent et le retélécharger demanderait un accord nommé.
- Section « Commandes » : la revérification de l'archive dans `publier` (`gpgv` et copie) n'y figurait pas au moment de la question.

- **Erratum de l'erratum (11/12, jalon I)** : la lecture de `xz-utils` dans la graine `627a3614` vaut pour la tâche **bookworm**. Sous la forme A de l'amorce (« Garder ubuntu:24.04 (A) »), la variante **noble** de `construire-builder` tourne dans l'image `ubuntu:24.04`, pas dans la graine ([dessin](u24-dessin.md)). Pour noble, la présence de `xz` n'est **pas mesurée** : c'est I5 du [jalon I](u24-i-predictions.md).

## Réponse

« Autoriser N4 (Reco.) », verbatim, réponse reçue à 2026-12-11T10:41:07Z (question posée à 10:40:48Z) : les trois étapes `local`, `publier` et `grafana`, arrêt sans reprise au premier écart. Script [`u24-node-n4.sh`](../u24-node-n4.sh) écrit ensuite, commité et relu avant tout lancement.

## Résultat (note du 11/12)

Script `u24-node-n4.sh` `b571487911d0f832`, lancé tel quel pour les trois étapes. **Q1 à Q9 tenues, 0 écart de mesure.**

- **`local`** ([journal](u24-node-n4-local.log), 10:47:05Z, dépôt `9baa0f21`, passage `local.Bb5fwm`) :
  - Q1 et Q2 : statut unique `VALIDSIG 5BE8A3F6…B168D356` ; sha256 `8cca2e7a67e8e7d21ba7929638b18c5ad1c77a3229c1105b687dd1522b7c3fc6`, égal au préfixe de N3 ; 34 798 980 octets ;
  - Q3 : le témoin négatif est refusé ;
  - Q4 et Q5 : deux layouts au même digest **`sha256:dcfc491f4db505a37f5a5e3df27f71f1e185782c38306e21d3cc8f39829002e4`** ; une couche, de digest égal au sha256 de l'archive, en `…node-archive.v1.tar+xz`.
- **`publier`** ([journal](u24-node-n4-publier.log), 10:47:11Z à 10:47:14Z, dépôt `c1f89fa9`, passage `publier.cUNUIW`) :
  - nouvelle vérification tenue ;
  - Q6 : **404** avant écriture ;
  - Q7 : deux poussées au digest prédit ;
  - Q8 : archive tirée identique, copie d'authentification effacée ;
  - **`NODE_ARCHIVE=sc-stockage.poc.test:5000/entrees/builders/node@sha256:dcfc491f4db505a37f5a5e3df27f71f1e185782c38306e21d3cc8f39829002e4`**, **définitif**. N5 lira cette valeur dans le journal.
- **`grafana`** ([journal](u24-node-n4-grafana.log), 10:52:32Z, dépôt `f81685e0`) : Q9, **6 lignes** d'audit de Zot (`poc-ecriture` sous `entrees/builders/node`) dans la fenêtre de `publier`, ± 60 s. Le détail des 6 lignes n'est pas lu (comptes seulement).
- **Écarts** : la requête Grafana passe par `/api/ds/query` et non `query_range` (erratum ci-dessus). L'état de sc-stockage n'a pas été lu avant ; Zot a répondu.
- **Effets laissés** : l'artefact dans Zot ; `16/u24-node-n4/` (`local.Bb5fwm`, `publier.cUNUIW`, `tire.PHClz2`), hors git. Le cache de N3 est gardé jusqu'à N5.

## Relectures

- Relecture du conseiller faite **après** le commit `0bbc6737`, avant la question. Retouches faites ensuite : `xz-utils` lu dans la graine ; observable de Q6 à trois issues, lecture anonyme sans configuration de l'hôte ; reprise ; section « Commandes » ; ligne `# fin` du journal de `publier` ; sous-dossiers neufs pour `local` ; budget « N1 à N5 ».
- **Ces retouches ne sont pas relues** par le conseiller.
- Script `u24-node-n4.sh` (`b571487911d0f832`) relu **après** le commit `69bb0a47`, lancé tel quel. Retouches des prédictions faites ensuite : erratum de la requête Grafana ; revérification dans `publier` ; effets laissés détaillés. Non relues.
- Résultat relu **après** le commit `96216c38`. Retouches faites ensuite : nom du dossier de tirage ; erratum sur le cache de N3 et sur la revérification ; Q9 dans le README et docs/03. Non relues.
