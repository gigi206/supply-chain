# Politique du replay indépendant de l'image de caddy (brique 21, étape D)

**Validée par le propriétaire** (« Oui », verbatim, 2026-12-30T11:29:44Z, sur « Valides-tu cette politique de rejeu, avec le niveau SLSA 3 revendiqué par comparaison ? »), puis modifiée le même jour sur sa décision : le délai de 24 h est levé pour cette image (« Ne tiens pas compte du délai de 24h », verbatim, 2026-12-30T21:46:19Z, puis « 2 », 2026-12-30T21:46:57Z, « Lever le délai et pousser » ; section 3). Elle est figée par le commit poussé que cite la VSA. Toute modification du texte est une nouvelle décision.

C'est la politique que le domaine de replay applique à l'image de caddy. La VSA la cite dans `policy.uri` (URL GitHub du fichier au commit qui la fige), avec son sha256.

Elle reprend la [politique de `sample-app`](../../10-independent-replay/politique-replay.md) (brique 10). Ne change que ce qui tient à caddy : les entrées (section 1), la version (section 2), le délai (section 3), le second moteur (section 4), le code (section 4 bis), le dépôt de la VSA (section 6) et les limites.

## 1. Provenance acceptée

Chaque condition est éliminatoire : un échec arrête le replay avant tout build.

1. La provenance est tirée d'un **bundle horodaté** de `horodatage/bundles`, copié par l'hôte en lecture anonyme. Dans la VM, chaque bundle est vérifié hors réseau :
   - signature avec la clé publique de Chains, prise hors bande dans ce dépôt ;
   - sujet égal à l'image ;
   - jeton RFC 3161 de la TSA.

   L'énoncé retenu est celui du bundle vérifié de l'`invocationId` demandé, jamais celui du transport. Cet `invocationId` est celui du PipelineRun, lu dans le journal de construction.
2. `_type`, `predicateType`, `builder.id` et `buildType` : mêmes valeurs que dans la brique 10.
3. Le sujet est l'image `builds/caddy`. Son digest est celui comparé à la section 4.
4. `resolvedDependencies` déclare, chacun avec un digest :
   - le commit (`git+https://…/workspace/caddy.git`, `sha1`) ;
   - la fermeture (`builds/fermetures/caddy`) ;
   - l'image de build (`plateforme/builder-go-voie-d`) ;
   - les bundles des tâches `preparer-entrees` et `construire-image`.

## 2. Entrées et recette

- **Commit** : lu dans un bundle git de `workspace/caddy`. L'arbre de travail est extrait au commit déclaré, propre.
- **Version** : lue dans les paramètres des deux TaskRun que porte la provenance signée, jamais dans le transport. Le replay est refusé si elle est absente, mal formée ou différente d'un TaskRun à l'autre, ou si le tag de ce nom ne désigne pas le commit déclaré.
- **Fermeture** : tirée par digest, puis digest recalculé.
- **Recette** : extraite du bundle `construire-image`, par le digest déclaré. Le Dockerfile est comparé au sha256 que la tâche contrôle. Les options de `buildctl` sont celles de la tâche, version comprise.
- **Contexte de build** : reproduit d'après le bundle `preparer-entrees`. Trois lignes doivent s'y trouver, sinon le replay est refusé : `git archive` du commit, tirage de la fermeture, contrôle du tag de la version.
- **Image de build déclarée** : elle sert seulement à lire la version de Go et l'environnement. Son contenu n'est ni exécuté ni réutilisé.

## 3. Indépendance du build

- **Image de build reconstruite dans le domaine** : Go officiel de go.dev, de la même version, vérifié par le sha256 publié ; busybox du paquet Debian `busybox-static` ; `Env` de l'image de build déclarée.
- **Seul écart volontaire à la recette signée** : le digest de l'image de build. Il est consigné, pas comparé.
- **Moteur** : BuildKit 0.25.2, archive vérifiée, comme dans la brique 10.
- **Caches froids** : `--no-cache`, et racine de BuildKit effacée au départ.
- **Sans réseau pendant le build** :
  - le lien de la VM est coupé, et le reconstructeur refuse de démarrer si une interface a encore sa porteuse ;
  - la VSA exige la porteuse à 0 au départ et à la fin ;
  - les compteurs de l'interface sont relus depuis l'hôte ;
  - le build doit finir avant le rétablissement du lien.
- **Délai** : **aucun délai minimal**. `timeVerified` doit être postérieur à `runDetails.metadata.finishedOn` de la provenance. C'est une **dérogation du propriétaire** pour cette image (« Ne tiens pas compte du délai de 24h », verbatim, 2026-12-30T21:46:19Z, puis « 2 », 2026-12-30T21:46:57Z, « Lever le délai et pousser ») : la règle du projet (`docs/01-exigences.md`) garde au moins 24 h. L'écart réel se lit dans la VSA et la provenance.

## 4. Verdict

- **`PASSED`** si toutes les conditions des sections 1 à 3 tiennent, et si **le digest de l'image reconstruite est égal au digest du sujet**.
- **`FAILED`** sinon. Aucune VSA n'est alors signée.
- **Second moteur, consigné sans entrer dans le verdict** : un `go build` direct, avec la même toolchain et les mêmes options. La recette n'emploie pas `-trimpath` : les chemins de compilation sont dans le binaire. Ce second build se fait donc dans un `chroot` aux chemins de la recette.

## 4 bis. Code du domaine

- Le code est versionné dans ce dépôt, dans la brique 21. Il est produit par `rejeu-caddy-copie.py`, depuis celui des briques 10 et 16 :
  - `rejeu-caddy/verifier_image.py`, `rejeu-caddy/rebuild.sh` et `rejeu-caddy/vsa.py`, joués dans la VM. Leurs sha256 sont **inscrits dans la VSA** (`verifier.version`), avec les versions de BuildKit et de Go ;
  - `rejeu-caddy.sh`, le pilote sur l'hôte. Son sha256 est journalisé, mais pas inscrit dans la VSA.
- Ce code n'est pas vérifié par le domaine lui-même.

## 5. Niveaux revendiqués (`verifiedLevels`)

- `SLSA_BUILD_LEVEL_3` : si la section 1 tient. Comme pour `sample-app`, ce niveau repose sur les mesures de la brique 08 (isolation, clé hors des nœuds de build). Le replay ne les refait pas. Elles valent pour caddy par comparaison, pas par une mesure propre : hors script, la tâche `construire-image` de caddy ne diffère de celle de `sample-app` que par le paramètre `version`. Même contexte de sécurité, privilégié sous Kata, et même nom, auquel tient la règle réseau. Son script remonte aussi `/bk` à une taille fixe, sans droit de plus.
- `POC_REPLAY_BIT_IDENTIQUE` : si le verdict est `PASSED`. C'est une valeur propre au PoC.

## 6. Signature et rangement de la VSA

- `verifier.id`, clé et signature : comme dans la brique 10.
- **Rangement** : en referrer OCI 1.1 de l'image, dans le dépôt séparé `builds/vsa/caddy`. La porte de la brique 08 dérive ce nom de celui de l'image.
- Chaque push est soumis à l'accord du propriétaire.

## Limites

- Les mêmes que la brique 10 : le propriétaire, ou le root de l'hôte, peut forger à la fois la provenance et la VSA.
- La provenance propre de la fermeture n'est pas vérifiée par le domaine. C'est la porte qui la vérifie.
- **La signature du tag par les auteurs de caddy n'est pas vérifiée**, ni ici ni par la plateforme. Le replay prouve que l'image vient du commit déclaré, pas que ce commit est celui qu'ils ont voulu publier.
- **Construction d'origine** : la coupure du réseau n'a pas été sondée pendant la construction de caddy par la plateforme. Elle repose sur la règle réseau qui vise la tâche `construire-image`, mesurée avec d'autres constructions. Le rejeu, lui, se fait lien coupé (section 3).
- Le délai de 24 h étant levé, ce replay ne garantit pas qu'un contenu dépendant du jour de construction serait détecté. L'attestation est, sur ce point, plus faible que celle de `sample-app` : l'écart réel est à lire dans la VSA.
- Une remise à zéro de Zot efface le bundle horodaté que désigne `inputAttestations`, et la VSA avec lui.

## Versions

- 30/12/2026 : première version, validée à 11:29:44Z (commit `173ed1e2`), délai de 24 h compris. Aucune VSA ne la cite.
- 30/12/2026, avant toute signature : délai de 24 h levé (section 3) et limite correspondante, sur décision du propriétaire.
