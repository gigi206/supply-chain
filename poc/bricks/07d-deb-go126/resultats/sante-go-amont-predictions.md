# Go amont : santé, reproductibilité, et signataires de golang-1.24, prédictions (2026-11-26T14:34:05Z)

**Décision du propriétaire** sur « Quelle source de Go pour le deb ? » : « Relevé et chiffrage de Go amont d'abord,
décision ensuite » (verbatim, **transmise par une session forkée** de cette conversation, non tapée ici). Ce n'est
accord pour aucune écriture : pas de verdict au doc 04 ni de correctif de `debian/` avant la décision. Corrections reçues
avec elle, à ne pas reprendre comme des faits : « pas d'équipe de sécurité pour backports » (G5 non tranché) ; Go amont
« reproductible, avec une équipe de sécurité » (non lu).

Constat de départ : **Go amont n'a aucun verdict au doc 04** (ni dans `tools/health/projects.tsv`), alors que la voie
image le compile depuis la 07c (toolchain `go1.26.11` vérifiée par go.dev et sum.golang.org).

Script : [sante-go-amont.sh](../sante-go-amont.sh), lectures publiques et anonymes, un passage, aucun binaire téléchargé.

| N° | Mesure | Prédiction |
|---|---|---|
| U1 | release la plus récente | ≤ 6 mois (go1.26.11 en novembre 2026) ; plusieurs versions mineures de 2026 annoncées avec des correctifs de sécurité |
| U2 | commits de golang/go sur 90 jours | au moins 1000 (plafond du relevé atteint) |
| U3 | domaines des adresses | `google.com` et `golang.org` en tête ; au moins 2 employeurs : **non tranché** (le domaine n'est pas l'employeur) |
| U4 | processus de sécurité | page de politique présente (go.dev/doc/security/policy) ; SECURITY.md : non tranché |
| U5 | signature des archives | sha256 publiés par go.dev ; `.asc` : non tranché |
| U6 | reproductibilité | source lue : billet go.dev/blog/rebuild, qui nomme gorebuild ; rapport go.dev/rebuild présent : non tranché |
| U7 | Scorecard | score présent ; valeur non tranchée |
| C1 | golang-1.24 de Debian | moins d'entrées visant trixie que backports n'en a pour 1.26 ; CVE marquées « no-dsa » ou « postponed » présentes (relevé de la 07c : « no DSA ») |

Critère : chaque ligne est un relevé ; aucune ne tranche seule. La comparaison et le chiffrage de Go amont dans la chaîne
deb (fermeture de sbuild, `Static-Built-Using`, `.buildinfo`, rejeu) sont écrits ensuite, par lecture du dépôt, puis la
décision est posée au propriétaire.

## Résultat (note de 2026-11-26T14:35:34Z)

Passage unique : [journal](sante-go-amont.log), 14:34:09Z, dépôt `21e60ff6`, 0 KO, code 0.

| N° | Mesuré |
|---|---|
| U1 | tenu pour la date : go1.27.0 publiée le 2026-08-19, go1.26.0 le 2026-02-10. **Non mesuré** : le compte des versions mineures (2) et des correctifs de sécurité (0) vient d'une expression qui ne lit pas le format de la page ; ces deux nombres ne valent rien |
| U2 | tenu : au moins 1000 commits sur 90 jours (plafond), 123 auteurs distincts |
| U3 | domaines : google.com 384, golang.org 285, gmail.com 170, loongson.cn 31, amazon.com 26, puis d'autres. Plusieurs organisations par domaine ; l'employeur n'est pas lu |
| U4 | SECURITY.md présent (HTTP 200) ; page de politique de sécurité présente (catégories PRIVATE et PUBLIC nommées) |
| U5 | sha256 et taille publiés par go.dev (`9849f4e0…`, 66 999 944 octets, ceux de la 07c) ; une signature `.asc` existe (HEAD 200) ; **sa clé n'est ni lue ni vérifiée** |
| U6 | source lue : billet « Perfectly Reproducible, Verified Go Toolchains » (go.dev/blog/rebuild, 43 phrases sur la reproductibilité, gorebuild nommé) ; rapport go.dev/rebuild présent, qui nomme go1.26.11. **Le verdict du rapport pour go1.26.11 n'est pas lu** |
| U7 | Scorecard 6,2 (23/11/2026) : Code-Review 10, Maintained 10, Security-Policy 10, Signed-Releases -1 (sans objet : pas de release GitHub) |
| C1 | `golang-1.24` de trixie : **1.24.4-1 seule**, aucune entrée visant trixie dans le changelog lu (1.24.12-1, experimental) ; 1 entrée et 1 signataire sur 12 mois, 0 sur 6 ; security-tracker : 102 CVE, 83 mentions « no-dsa » |

Lecture : le Go de trixie, celui du deb en service, ne reçoit pas de correctif (C1). Backports suit Go 1.26 en 2 à 10
jours avec 2 signataires sur 6 mois. Go amont publie lui-même, avec une politique de sécurité, une reproductibilité
vérifiée par un outil public (U6, verdict non lu) et un Scorecard de 6,2.

## Additif après relecture du conseiller (note de 2026-11-26T14:38:39Z) : lectures hors ligne des fichiers en cache

Aucune nouvelle requête : `rapport.html`, `release.html` et l'index de backports du 26/11, gardés sous
`~/.cache/supply-chain-poc/07d/`.

- **U6, verdict lu** : le rapport de gorebuild marque `go1.26.11.linux-amd64.tar.gz` « ✅ », avec « PASS: rebuilt with
  GOOS=linux GOARCH=amd64 » et l'empreinte `9849f4e04ee35303` (celle de go.dev et de la 07c) ; aucune croix « ❌ » dans le
  rapport. La reproductibilité de cette archive est donc **lue**, par l'outil public de l'équipe Go (pas refaite ici).
  Côté Debian, la reproductibilité du paquet de backports **n'est pas lue**.
- **U1 refait** (expression essayée sur le fichier) : 12 versions de Go 1.26 entre le 10/02 et le 10/11/2026 ; 28 versions
  mineures publiées en 2026 toutes branches confondues, dont 22 annoncées avec des correctifs de sécurité. Politique lue :
  chaque version majeure est supportée jusqu'à la publication de la deuxième version majeure suivante. Go 1.27.0 est
  sortie le 19/08/2026 : **Go 1.26 sortira du support à la sortie de Go 1.28** (date non lue). Cela vaut pour backports
  comme pour Go amont. Backports porte déjà `golang-1.27-go` **1.27.4-1~bpo13+1** (Go 1.27.4 publiée le 10/11/2026).
  Le périmètre de la 07d (Go 1.26) ne change pas sans décision.
- **C1 reformulé** : le changelog lu est celui de 1.24.12-1 (experimental) ; « 1 signataire sur 12 mois » ne décrit pas
  trixie. Ce qui est établi : 1.24.4-1 est toujours la version de trixie après la 13.8 (index du 26/11 : les 4 lignes Go du
  verrou y sont identiques). L'archive de sécurité de Debian n'est pas lue ; « 83 » est un compte de mentions de
  « no-dsa » sur la page du tracker, pas un compte de CVE.
