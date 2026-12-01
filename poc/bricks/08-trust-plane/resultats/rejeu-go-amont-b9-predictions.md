# Rejeu de zéro « go-amont », B9 : artefact de packaging depuis poc/packaging basculé, prédictions (2026-12-01T10:29:55Z)

Après « continue » (10:28Z), à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni
cluster, ni Zot, seulement des layouts OCI locaux. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b9-banc` est effacé
à la fin. `poc/packaging` n'est pas touché : la bascule D1 est simulée sur une copie de HEAD. Script :
[rejeu-go-amont-b9-banc.sh](rejeu-go-amont-b9-banc.sh). Journal : `rejeu-go-amont-b9-banc.log`, jamais réécrit.

## Pourquoi

La pipeline signée `sample-app-deb` (`8ca3739a`, B5d) référence par digest le packaging
`entrees/sample-app/packaging-deb@d4b7f14c`. La 07d l'a publié depuis sa variante (`07d-deb-go126/packaging`, R3). Le protocole
le fait publier par le rejeu depuis `poc/packaging`, après la bascule D1. R2 a affirmé « même digest quel que soit l'emplacement »
sans le mesurer sur `poc/packaging`.

`poc/packaging` porte aussi l'empaquetage rpm de la 05 (`sample-app.spec`, `verrou-rpm.json`), `sources.sh` et un README. La
commande de `s4c.sh`, reprise par `deb-go-4.sh`, ne pousse que `debian/**` et `verrou-deb.txt`. La bascule simulée remplace donc
ces deux éléments, et rien d'autre.

Aucune lecture par tag de `packaging-deb` n'existe hors des scripts de publication (`git grep 'packaging-deb:'` : seulement
`deb-go.sh` et `deb-go-4.sh`). Le tag reste un choix de lisibilité.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | outils et état | oras 1.3.6 ; `poc/packaging` et la variante sans modification hors commit |
| B (3) | `pousser` de `deb-go-4.sh` | contenue telle quelle ; ligne `TYPE=` présente ; date de création fixe |
| H (1) | témoin : `poc/packaging` de HEAD, deux layouts | `f0ed7a71` deux fois (packaging de la 06 en service) |
| V (1) | variante de la 07d de HEAD, deux layouts | `d4b7f14c` deux fois |
| D (3) | bascule simulée | `d4b7f14c` deux fois ; fichiers hors artefact inchangés ; changements : `A debian/sample-app.lintian-overrides`, `M` changelog, control, copyright, rules et `verrou-deb.txt` |
| U (2) | fuseaux | `d4b7f14c` sous UTC et sous Europe/Paris |

Bilan prédit : 13 OK, 0 KO. Durée : quelques secondes. Place : moins de 1 Mio.

## Critère

- 13 OK : B9 est tenue à sec. B9 = `pousser` de `deb-go-4.sh` depuis `poc/packaging` après D1, comparé à `d4b7f14c` épinglé
  en citant `deb-go-4-publier.log`. D1 se réduit à copier `debian/` et `verrou-deb.txt` de la variante.
- Un digest différent en D (mais égal en V) : la bascule simulée n'est pas fidèle, ou un fichier du dossier entre dans
  l'artefact. C'est un constat ; la forme de D1 est à revoir.
- Un KO en H : la méthode ne reproduit pas le packaging de la 06, et le banc ne prouve rien.

Non couvert : la publication dans le vrai Zot (TLS, `poc-ecriture`) et les autres lecteurs de `poc/packaging` que D1 touche
(`deb-go-4.sh prealables` P2, `s4c.sh`, `s4b.sh`, la 05). Ils sont à relire à l'étape D1.

## Résultat (note de 2026-12-01T10:30:27Z)

Passage unique lancé à 10:30:16Z sur le dépôt `74655781`. Journal : [rejeu-go-amont-b9-banc.log](rejeu-go-amont-b9-banc.log).
Bilan : 13 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé et `poc/packaging` n'a pas changé.

- H : la méthode reproduit `f0ed7a71`, le packaging de la 06 en service, depuis `poc/packaging` de HEAD.
- V et D : `d4b7f14c` deux fois depuis la variante, et deux fois depuis `poc/packaging` après la bascule simulée. R2
  (« même digest quel que soit l'emplacement ») est donc mesuré sur `poc/packaging`.
- D : la bascule ajoute `debian/sample-app.lintian-overrides` et modifie `changelog`, `control`, `copyright`, `rules` et
  `verrou-deb.txt`. Les fichiers rpm, `sources.sh` et le README sont inchangés.
- U : le fuseau ne change rien.

Verdict : **B9 tenue à sec.** B9 = `pousser` de `deb-go-4.sh` depuis `poc/packaging` après D1, comparé à `d4b7f14c`. D1
copie `debian/` et `verrou-deb.txt` de la variante. Ses autres lecteurs restent à relire à l'étape D1.
