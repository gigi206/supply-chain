# Jalon B17 : provenance générée par la construction (prédictions)

Écrites le 27/11/2026, avant la construction. Choix du propriétaire : « Provenance automatique ».

## Ce qui est fait

[b17.sh](../b17.sh) construit `web`, `app` et l'image depuis un commit, puis écrit la provenance. Il est lancé comme service utilisateur.

1. **Refus d'avance**, sans rien construire, dans trois cas :
   - l'arbre git n'est pas propre ;
   - le script n'est pas identique à sa version dans le commit construit (`HEAD`) ;
   - le journal visé existe déjà.

   Le journal est écrit hors du dépôt pendant la construction, puis copié dans `resultats/` à la fin.
2. **Évaluation et construction** depuis `git+file://<dépôt>?rev=<HEAD>&dir=poc/benchmarks/nix/b15`, et non depuis l'arbre de travail.
3. **Store neuf** `~/.cache/supply-chain-poc/nix-b17/racine`, avec les mêmes options qu'en B15.
   - Son seul substitut est une **vue** de `cache-openbao` sans les narinfo des trois produits. Les produits sont donc construits ici, et non substitués.
   - La vue est faite de liens symboliques vers les narinfo et `nar/`. Les noms des produits exclus sont calculés par évaluation, pas écrits dans le script.
4. **Heures :** mesurées par le script juste avant et juste après `nix build`.
5. **Provenance :** écrite seulement si la construction a réussi, par [b17-provenance.py](../b17-provenance.py), dans `resultats/b17-provenance.enonce.json`. Elle n'est pas signée. La signer demanderait un jeton fils, donc un accord.

   Tous les champs sont calculés pendant le passage, aucun n'est recopié :
   - **sujets :** sha256 de l'archive de l'image et des binaires sous `bin/` ; NarHash de `web` ;
   - **commit :** `HEAD`, et le blob git du script ;
   - **options :** celles réellement passées à `nix build` ;
   - **heures et identifiant d'invocation :** les heures mesurées et `$INVOCATION_ID` de systemd ;
   - **verrou :** les entrées de `nix flake metadata` ;
   - **sources :** toutes les dérivations à sortie fixe (FOD) de la fermeture, avec URL et empreinte ;
   - **chemins substitués :** ceux qui portent la signature `supply-chain-nix-1`, avec leur NarHash.
6. **Comparaison avec B15 :** les NarHash des trois produits sont comparés à ceux publiés en B16. C'est une seconde construction indépendante de la première, sur la même machine.

## Témoins, avant la construction longue

- **T1 :** un fichier non suivi dans le dépôt fait refuser le passage, sans store ni provenance.
- **T2 :** un attribut inexistant fait échouer `nix build`, et le passage s'arrête sans provenance (`TEMOIN=echec`).

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| P1 | T1 refuse (arbre non propre), sans créer de store ni de provenance | journal du témoin |
| P2 | T2 échoue, sans provenance | journal du témoin |
| P3 | La construction réussit : environ 518 dérivations construites et 147 chemins substitués. La durée n'est pas prédite, elle sera mesurée (B15 : 5 125 s, dont environ 20 min perdues sur l'origine de getopt) | journal |
| P4 | Les NarHash de `web`, `app` et de l'image sont égaux à ceux de B15 et B16 | comparaison |
| P5 | Le nombre de sources listées dans la provenance est égal au nombre de FOD de la fermeture. Celles sans URL lisible sont comptées et nommées, pas omises | journal, `jq` |
| P6 | Les sha256 des sujets sont égaux à ceux des fichiers (`sha256sum`), et chaque champ requis pour L1 (`buildType`, `externalParameters`, `builder.id`) est présent et non vide | contrôles du script |
| P7 | Aucune valeur de la provenance n'est écrite en dur dans le script, hormis deux constantes : `buildType` et `builder.id` (des URN) | relecture du code |

## Critère L1, auto-évaluation

Je ne revendiquerai L1 que si les trois exigences citées de la spec 1.2 sont chacune tenues par une mesure :

1. **« Automatically generate provenance »** : la provenance sort du passage qui construit, sans intervention, et elle n'existe pas quand la construction échoue (P1, P2, P7).
2. **« unambiguously identifies the output package by cryptographic digest »** : les sujets portent des sha256 vérifiés contre les fichiers (P6).
3. **« describes how that package was produced »** : commit, attributs, options, sources et substitutions y figurent (P5, P6).

**Si l'une échoue, je ne revendique pas L1.** Même tenue, ce sera une auto-évaluation : la spec définit L1 par la plateforme, et le texte des niveaux m'est parvenu par un résumé dont le tableau avait perdu ses colonnes.

## Hors de portée

- **Signature :** l'accord pour un jeton fils sera demandé à la fin.
- **L2 et L3 :** toujours exclus (portable, compte qui construit détenant la racine).
- **Ancienne provenance :** celle de B16 (`b16-provenance.*`) n'est pas réécrite. `b17.md` dira laquelle remplace l'autre.
