# Avis de l'image de prefetch de closure, un par ligne

Base Grype du 2026-12-23T06:20:21Z, image `92150d07…`. Classes et preuves : [cadrage-tri-avis.md](../cadrage-tri-avis.md).

## Avis donnés par Grype (`banc/tri_avis.sh classes`)

123 avis, une classe chacun : {'A': 23, 'B': 19, 'C': 34, 'D': 23, 'E': 24}
gravité par classe : {'A': {'Low': 1, 'Medium': 2, 'High': 18, 'Critical': 2}, 'B': {'Medium': 2, 'Unknown': 1, 'High': 16}, 'E': {'Critical': 1, 'High': 18, 'Medium': 5}, 'C': {'Medium': 19, 'Low': 4, 'High': 10, 'Negligible': 1}, 'D': {'High': 18, 'Medium': 5}}

| classe | paquet | version | avis | alias | gravité (Grype) | KEV | corrigé en | raison |
|---|---|---|---|---|---|---|---|---|
| D | brace-expansion | 2.0.2 | GHSA-3jxr-9vmj-r5cp | CVE-2026-13149 | High | non | 2.1.2 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-6j4f-fj2g-mc7p | CVE-2026-102276 | High | non | 2.1.5 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-f886-m6hf-6m8v | CVE-2026-33750 | Medium | non | 2.0.3 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-mh99-v99m-4gvg | CVE-2026-14257 | High | non | 2.1.3 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-q2hr-2g5m-vwhr | CVE-2026-102277 | Medium | non | 2.1.7 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-qhr7-859c-m2p7 | CVE-2026-102278 | High | non | 2.1.6 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | brace-expansion | 2.0.2 | GHSA-rgw5-rvv9-x895 | CVE-2026-69152 | High | non | 2.1.4 | motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré |
| D | minimatch | 9.0.9 | GHSA-g3hv-75wg-m249 | CVE-2026-118764 | Medium | non | 11.0.1 | idem, par glob (optimizationLevel 2) |
| D | semver | 7.7.4 | GHSA-rfgr-cjwv-66j6 | CVE-2026-137201 | Medium | non | 7.8.6 | plages de versions du verrou du projet : déni de service, lu, non mesuré |
| D | tar | 7.5.22 | GHSA-343g-5v7x-x325 | CVE-2026-140118 | High | non | 8.0.0 | épuisement de mémoire par un linkpath profond : MESURÉ à travers npm (4 000 segments : 2 s, 525 Mo) |
| D | tar | 7.5.22 | GHSA-5qxq-cgm8-6j7r | CVE-2026-140119 | High | non | 8.0.0 | épuisement de mémoire par un linkpath profond : MESURÉ à travers npm (4 000 segments : 2 s, 525 Mo) |
| D | tar | 7.5.22 | GHSA-7c32-79xj-j3jp | CVE-2026-140240 | High | non | 8.0.2 | épuisement de mémoire par un linkpath profond : MESURÉ à travers npm (4 000 segments : 2 s, 525 Mo) |
| D | tar | 7.5.22 | GHSA-9239-v992-p74f | CVE-2026-140229 | High | non | 8.0.0 | épuisement de mémoire à la décompression ; lu, non mesuré |
| D | tar | 7.5.22 | GHSA-98v3-7xjr-fg83 | CVE-2026-140251 | High | non | 8.0.0 | extraction jamais finie : MESURÉ à travers npm ; npm ci sort en code 1 |
| D | tar | 7.5.22 | GHSA-9hmx-4f52-v64x | CVE-2026-140231 | High | non | 8.0.0 | épuisement de mémoire à la décompression ; lu, non mesuré |
| D | tar | 7.5.22 | GHSA-ffhw-4r4q-5cwv | CVE-2026-140239 | High | non | 8.0.0 | linkpath global posé sur un fichier : sert les dénis de service ci-dessus |
| D | tar | 7.5.22 | GHSA-mpg7-vg3p-wc3m | CVE-2026-140238 | High | non | 8.0.0 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-p96f-8xj2-g85p | CVE-2026-140237 | Medium | non | 8.0.0 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-ph3c-p786-j4rp | CVE-2026-140242 | High | non | 7.5.24 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-qv2w-fc3h-pm27 | CVE-2026-140236 | High | non | 8.0.0 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-rgjp-p5j7-w36x | CVE-2026-140235 | High | non | 8.0.0 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-wpwg-r92p-fjjh | CVE-2026-140234 | High | non | 8.0.0 | noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette |
| D | tar | 7.5.22 | GHSA-xm6h-2993-3ch9 | CVE-2026-140230 | High | non | 8.0.0 | épuisement de mémoire par un linkpath profond : MESURÉ à travers npm (4 000 segments : 2 s, 525 Mo) |
| C | @sigstore/core | 2.0.0 | GHSA-jfc7-64v2-mr8c | CVE-2026-48758 | Medium | non | 3.2.1 | chargé ; la vérification de signatures n'est activée que par npm audit signatures |
| C | busybox | 1.37.0 | CVE-2024-58251 |  | Low | non | - | netstat, non appelé par la tâche ; non corrigé |
| C | glob | 10.5.0 | GHSA-3g3m-2fjr-6pw4 | CVE-2026-118773 | Medium | non | 13.0.7 | interruption par AbortSignal, non employée |
| C | golang.org/x/text | v0.37.0 | GO-2026-5970 | CVE-2026-56852 | High | non | 0.39.0 | NON corrigé dans Go 1.27.5 et lié dans closure par net/http ; blocage non atteint par les fonctions employées (essai avec témoin, resultats/tri-avis-image.txt) |
| C | http-cache-semantics | 4.2.0 | GHSA-f27v-pv5m-c5g6 | CVE-2026-93750 | High | non | 4.3.0 | cache partagé entre utilisateurs ; ici un cache neuf par demande |
| C | ip-address | 10.1.0 | GHSA-h3mg-xc3c-68pw | CVE-2026-101911 | Medium | non | 10.7.1 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | ip-address | 10.1.0 | GHSA-j6r3-76f7-8jcv | CVE-2026-101912 | Medium | non | 10.7.1 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | ip-address | 10.1.0 | GHSA-mwp4-54f8-5fhr | CVE-2026-69192 | High | non | 10.3.1 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | ip-address | 10.1.0 | GHSA-rpw4-54j3-4h4q | CVE-2026-101913 | Medium | non | 10.5.1 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | ip-address | 10.1.0 | GHSA-rxp7-6hxx-x8q5 | CVE-2026-111997 | Medium | non | 10.7.4 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | ip-address | 10.1.0 | GHSA-v2v4-37r5-5v8g | CVE-2026-42338 | Medium | non | 10.1.1 | ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas |
| C | minimatch | 9.0.9 | GHSA-c859-jr93-m5j4 | CVE-2026-140006 | Medium | non | 11.0.8 | minimatch.escape, non appelé par npm |
| C | openssl | 3.5.9 | CVE-2026-107493 |  | High | non | 1.0.2zt, 1.1.1zk, 3.0.24, 3.5.10, 4.0.4, 4.1.1 | demande une pile fournie par l'appelant ; curl passe NULL (lu) ; greffon pkinit de krb5 non lu, sans configuration krb5 |
| C | openssl | 3.5.9 | CVE-2026-120666 |  | Medium | non | 3.0.24, 3.5.10, 4.0.4, 4.1.1 | AES-SIV et AES-GCM-SIV par l'API directe ; npm n'en demande pas, TLS non plus |
| C | openssl | 3.5.9 | CVE-2026-121482 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | demande le contrôle des listes de révocation, que node et curl n'activent que sur option |
| C | openssl | 3.5.9 | CVE-2026-35190 |  | Medium | non | 3.5.10, 4.0.4, 4.1.1 | serveur TLS avec l'option Suite B ; rien ici ne sert en TLS par OpenSSL |
| C | openssl | 3.5.9 | CVE-2026-88823 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | AES-SIV et AES-GCM-SIV par l'API directe ; npm n'en demande pas, TLS non plus |
| C | openssl | 3.5.9 | CVE-2026-95692 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | AES-SIV et AES-GCM-SIV par l'API directe ; npm n'en demande pas, TLS non plus |
| C | pacote | 19.0.2 | GHSA-w4pp-8pjf-rmxw | CVE-2026-9496 | High | non | 21.5.1 | dépendances git ; closure les remplace par des fichiers locaux |
| C | pacote | 20.0.1 | GHSA-w4pp-8pjf-rmxw | CVE-2026-9496 | High | non | 21.5.1 | dépendances git ; closure les remplace par des fichiers locaux |
| C | postcss-selector-parser | 7.1.1 | GHSA-67xj-gfww-g738 | CVE-2026-144684 | Medium | non | 7.1.8 | sélecteurs de npm query et npm sbom, pas de npm ci |
| C | postcss-selector-parser | 7.1.1 | GHSA-rj75-hqrm-r3gf | CVE-2026-104844 | Medium | non | 7.1.6 | sélecteurs de npm query et npm sbom, pas de npm ci |
| C | postcss-selector-parser | 7.1.1 | GHSA-w9m9-85wc-3x92 | CVE-2026-9358 | Low | non | 7.1.3 | sélecteurs de npm query et npm sbom, pas de npm ci |
| C | python | 3.13.18 | CVE-2025-15367 |  | Medium | non | 3.15.0a6 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-103995 |  | Low | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-115559 |  | Medium | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-115791 |  | Medium | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-116566 |  | Medium | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-124249 |  | Medium | non | 3.14.11, 3.15.3, 3.16.0a2 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-147483 |  | Medium | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-16052 |  | Low | non | 3.16.0 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | python | 3.13.18 | CVE-2026-19552 |  | Negligible | non | 3.16.0a2 | Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé |
| C | sigstore | 3.1.0 | GHSA-52v5-jr5w-gjxr | CVE-2026-48815 | High | non | 4.1.1 | idem |
| C | sqlite | 3.54.1 | CVE-2026-152923 |  | Medium | non | - | SQL choisi par l'attaquant sur FTS5 ; ni npm ci ni le script Python n'ouvrent de base |
| E | cross-spawn | 7.0.6 | GHSA-ghv9-86vm-4v8m | CVE-2026-137199 | Critical | non | 7.1.0 | Windows seulement ; module non chargé par npm ci |
| E | cross-spawn | 7.0.6 | GHSA-m6qr-m48x-3xhh | CVE-2026-137198 | High | non | 7.1.0 | Windows seulement ; module non chargé par npm ci |
| E | cross-spawn | 7.0.6 | GHSA-w3gc-668g-rf8f | CVE-2026-137197 | High | non | 7.1.1 | Windows seulement ; module non chargé par npm ci |
| E | openssl | 3.5.9 | CVE-2026-107494 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée |
| E | openssl | 3.5.9 | CVE-2026-107496 |  | High | non | 1.0.2zt, 1.1.1zk, 3.0.24, 3.5.10, 4.0.4, 4.1.1 | CMS_encrypt : idem |
| E | openssl | 3.5.9 | CVE-2026-124709 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée |
| E | openssl | 3.5.9 | CVE-2026-84785 |  | Medium | non | 3.5.10, 4.0.4, 4.1.1 | pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée |
| E | openssl | 3.5.9 | CVE-2026-84786 |  | High | non | 1.1.1zk, 3.0.24, 3.5.10, 4.0.4, 4.1.1 | DANE : idem |
| E | openssl | 3.5.9 | CVE-2026-88822 |  | Medium | non | 3.5.10, 4.0.4, 4.1.1 | pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée |
| E | openssl | 3.5.9 | CVE-2026-95690 |  | Medium | non | 1.0.2zt, 1.1.1zk, 3.0.24, 3.5.10, 4.0.4, 4.1.1 | DTLS : aucun binaire ne nomme ses fonctions d'entrée |
| E | openssl | 3.5.9 | CVE-2026-95691 |  | High | non | 3.5.10, 4.0.4, 4.1.1 | pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée |
| E | picomatch | 4.0.3 | GHSA-3v7f-55p6-f55p | CVE-2026-33672 | Medium | non | 4.0.4 | module non chargé par npm ci |
| E | picomatch | 4.0.3 | GHSA-c2c7-rcm5-vvqj | CVE-2026-33671 | High | non | 4.0.4 | module non chargé par npm ci |
| E | promzard | 2.0.0 | GHSA-fc4x-77cm-c82f | CVE-2026-127109 | High | non | not-fixed | module non chargé par npm ci (sert à npm init) |
| E | python | 3.13.18 | CVE-2026-107784 |  | Medium | non | 3.16.0 | Windows seulement |
| E | tar | 7.5.22 | GHSA-25mm-r35j-6hgm | CVE-2026-140252 | High | non | 8.0.0 | extraction synchrone ; npm extrait en asynchrone |
| E | tar | 7.5.22 | GHSA-3wwj-8j6r-q339 | CVE-2026-140250 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-4pf9-5fpx-xmr6 | CVE-2026-140249 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-6wwr-g865-f46r | CVE-2026-140248 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-72fp-85cc-g945 | CVE-2026-140241 | High | non | 8.0.0 | node sans zstd ; celui de l'image l'a |
| E | tar | 7.5.22 | GHSA-gvrf-jx37-rjv5 | CVE-2026-140247 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-hqgx-p3r3-2cfg | CVE-2026-140246 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-jmj2-9c5q-vw73 | CVE-2026-140245 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| E | tar | 7.5.22 | GHSA-mhqm-9wj8-w7r4 | CVE-2026-140244 | High | non | 8.0.0 | évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm) |
| B | ada | 4.1.1 | CVE-2024-9410 |  | Medium | non | 2024-10-01 | homonyme : l'avis vise le site Ada.cx, pas la bibliothèque ada |
| B | golang.org/x/crypto | v0.52.1-0.20260526024921-9beb694f9766 | GO-2026-5932 |  | Unknown | non | 0.58.1-0.20261009181718-2f1f834330b2 | paquets ssh et openpgp absents des sources livrées et des binaires |
| B | golang.org/x/crypto | v0.52.1-0.20260526024921-9beb694f9766 | GO-2026-6303 | CVE-2026-56854 | High | non | 0.55.0 | paquets ssh et openpgp absents des sources livrées et des binaires |
| B | golang.org/x/crypto | v0.52.1-0.20260526024921-9beb694f9766 | GO-2026-6354 | CVE-2026-78662 | High | non | 0.56.0 | paquets ssh et openpgp absents des sources livrées et des binaires |
| B | golang.org/x/crypto | v0.52.1-0.20260526024921-9beb694f9766 | GO-2026-6355 | CVE-2026-56855 | High | non | 0.56.0 | paquets ssh et openpgp absents des sources livrées et des binaires |
| B | golang.org/x/mod | v0.14.0 | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.14.0 | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.19.0 | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.19.0 | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.20.0 | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.20.0 | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.29.0 | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.29.0 | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.33.0 | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/mod | v0.33.0 | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | go.mod des générateurs d'assembleur de Go : le module n'est pas livré |
| B | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6860 | CVE-2026-78661 | High | non | 0.62.0 | paquet html absent |
| B | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6866 | CVE-2026-97045 | Medium | non | 0.62.0 | paquet html absent |
| B | golang.org/x/text | v0.37.0 | GO-2026-6629 | CVE-2026-56851 | High | non | 0.41.0 | paquet secure/precis absent |
| B | sqlite | 3.54.1 | CVE-2026-119586 |  | High | non | - | vise le programme sqlite3, absent de l'image (nixpkgs le corrige aussi) |
| A | busybox | 1.37.0 | CVE-2025-46394 |  | Low | non | - | correctif de nixpkgs, contenu lu |
| A | busybox | 1.37.0 | CVE-2025-60876 |  | Medium | non | - | correctif de nixpkgs, contenu lu |
| A | golang.org/x/mod | v0.36.1-0.20261204171627-32bf2f0c693c | GO-2026-6179 | CVE-2026-56865 | High | non | 0.40.0 | plage « toolchain » de l'avis officiel : corrigé en Go 1.27.0-rc.3 |
| A | golang.org/x/mod | v0.36.1-0.20261204171627-32bf2f0c693c | GO-2026-6180 | CVE-2026-56864 | High | non | 0.40.0 | plage « toolchain » de l'avis officiel : corrigé en Go 1.27.0-rc.3 |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-5026 | CVE-2026-39821 | High | non | 0.57.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-5942 | CVE-2026-46600 | High | non | 0.56.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6603 | CVE-2026-78659 | High | non | 0.60.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6610 | CVE-2026-78660 | High | non | 0.60.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6611 | CVE-2026-78669 | High | non | 0.60.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6612 | CVE-2026-78663 | Critical | non | 0.60.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-6617 | CVE-2026-97032 | High | non | 0.60.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-7051 | CVE-2026-97044 | High | non | 0.64.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | golang.org/x/net | v0.55.1-0.20261201025511-4a8894ccf416 | GO-2026-7052 | CVE-2026-97047 | High | non | 0.64.0 | plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go) |
| A | libssh2 | 1.11.1 | CVE-2025-15661 |  | Medium | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-55199 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-55200 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-58050 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-58051 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-66032 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-66033 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-66034 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-66035 |  | High | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |
| A | libssh2 | 1.11.1 | CVE-2026-7598 |  | Critical | non | - | correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image |

## Avis masqués par les noms Nix (`banc/tri_avis.sh noms`)

46 avis déjà triés ; 45 avis masqués, une classe chacun : {'A': 16, 'B': 7, 'C': 7, 'D': 2, 'E': 13} ; KEV : 0

| classe | produit | avis | gravité (Grype) | raison |
|---|---|---|---|---|
| D | glibc | CVE-2026-121758 | Medium | git ouvre le module de conversion que nomme le dépôt cloné (MESURÉ) ; effet lu : git tombe, la tâche échoue. NON corrigé |
| D | glibc | CVE-2026-124024 | Medium | git ouvre le module de conversion que nomme le dépôt cloné (MESURÉ) ; effet lu : git tombe, la tâche échoue. NON corrigé |
| C | coreutils | CVE-2016-2781 | Medium | chroot --userspec, non appelé par la tâche |
| C | glibc | CVE-2010-4756 | Medium | motif glob choisi par l'attaquant ; seule la bibliothèque GSSAPI de krb5 appelle glob |
| C | glibc | CVE-2019-1010022 | Critical | contournement d'une protection, exige déjà une autre faille ; contesté par glibc |
| C | glibc | CVE-2019-1010024 | Medium | contournement d'une protection, exige déjà une autre faille ; contesté par glibc |
| C | glibc | CVE-2019-1010025 | Medium | contournement d'une protection, exige déjà une autre faille ; contesté par glibc |
| C | glibc | CVE-2026-126765 | Low | motif glob choisi par l'attaquant ; seule la bibliothèque GSSAPI de krb5 appelle glob |
| C | glibc | CVE-2026-145112 | Low | manque de mémoire pendant une expression régulière ; celles de la tâche sont écrites par nous, git log et git checkout n'en lisent pas dans le dépôt (jugé). NON corrigé |
| E | gcc | CVE-2023-4039 | Medium | AArch64 seulement ; image x86_64 |
| E | glibc | CVE-2026-136270 | High | demande un programme setuid ou setgid : aucun dans l'image |
| E | glibc | CVE-2026-146837 | High | catopen : aucun binaire hors glibc ne l'appelle |
| E | glibc | CVE-2026-146838 | High | locale yi_US : l'image n'a que C.utf8 |
| E | glibc | CVE-2026-95818 | Low | demande un programme setuid ou setgid : aucun dans l'image |
| E | international_components_for_unicode | CVE-2026-137326 | High | ni node ni libicui18n ne nomment ucnv_setSubstString, ucnv_clone ou ucnv_safeClone. NON corrigé |
| E | libexpat | CVE-2026-137951 | Medium | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | libexpat | CVE-2026-137992 | High | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | libexpat | CVE-2026-139881 | Medium | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | libexpat | CVE-2026-141595 | High | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | libexpat | CVE-2026-141596 | High | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | libexpat | CVE-2026-154165 | High | XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé |
| E | util-linux | CVE-2026-53613 | High | montage restreint par un programme setuid : aucun setuid ; libmount est là, mais aucun binaire ne la charge |
| B | curl | CVE-2013-2617 | High | homonyme : paquet Ruby curl |
| B | glibc | CVE-2019-1010023 | High | vise ldd, absent de l'image |
| B | kerberos_5 | CVE-2007-3149 | High | vise sudo, absent |
| B | libidn2 | GHSA-j6m4-68hc-mqq9 | Critical | homonyme : paquet npm malveillant du même nom |
| B | util-linux | CVE-2026-3184 | Medium | vise le programme login d'util-linux, absent (bibliothèques seules) |
| B | zlib | CVE-2023-6992 | Medium | vise la variante de zlib tenue par Cloudflare ; l'image a zlib d'origine |
| B | zlib | GHSA-g857-hhfv-j68w | Medium | homonyme : zlib de Ruby |
| A | glibc | CVE-2026-0861 | High | versions 2.30 à 2.42 selon l'avis de glibc ; ici 2.44 |
| A | glibc | CVE-2026-100290 | Low | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-115819 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-18374 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-19499 | High | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-19542 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-77117 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-80489 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-84243 | High | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-8674 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-86805 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-89092 | Medium | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | glibc | CVE-2026-97399 | Low | correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79) |
| A | sqlite | BIT-sqlite-2024-0232 | Medium | corrigé en 3.43.2, 3.49.1 et 3.50.2 selon les avis CVE ; ici 3.54.1 |
| A | sqlite | BIT-sqlite-2025-29088 | Medium | corrigé en 3.43.2, 3.49.1 et 3.50.2 selon les avis CVE ; ici 3.54.1 |
| A | sqlite | BIT-sqlite-2025-6965 | High | corrigé en 3.43.2, 3.49.1 et 3.50.2 selon les avis CVE ; ici 3.54.1 |
