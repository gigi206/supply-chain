# B : Nix comme moteur de build (Go et OCI)

**But** : noter Nix sur la grille B de l'ADR 0000, face à la référence Hermeto + BuildKit (démon éphémère), sur `poc/sample-app`.

## Protocole (≤ 3 jours)

**Référence (Hermeto + BuildKit)** :
1. Prefetch Hermeto (gomod, npm), puis fermeture archivée (OCI, fichier par fichier) et SBOM Hermeto.
2. Build du binaire Go (`-trimpath`, `CGO_ENABLED=0`, `GOFLAGS=-mod=readonly`, `GOTOOLCHAIN=local`, fermeture servie en `GOPROXY`) et de l'image (BuildKit, `SOURCE_DATE_EPOCH`, `rewrite-timestamp`), sans réseau. Script : [`reference/hermeto.sh`](reference/hermeto.sh) (prefetch, 2 builds hors réseau, 3 tests d'altération de la fermeture).

**Candidat (Nix)** :
1. `flake.nix` épinglé (nixpkgs par révision) : `buildGoModule` (`vendorHash`), `buildNpmPackage` (`npmDepsHash`), image `dockerTools.buildLayeredImage` ou `nix2container`.
2. `nix build` puis `nix build --rebuild` (vérification intégrée), sur 2 hôtes et à ≥ 1 h d'écart (B-1).
3. Archive de la fermeture : `nix copy --to file://…` ou `nix-store --export`, puis rebuild **egress bloqué** à partir de cette seule archive (B-2). Mesurer la taille et la déduplication entre 2 versions de sample-app (B-3).
4. SBOM : sbomnix et Syft sur l'image. Mesurer le taux de composants corrélés par Grype et DT (B-4 ; attention aux `pkg:nix`).
5. Dans une tâche Tekton : sandbox Nix en pod **userns** (sans privilège), sujets et `resolvedDependencies` dans la provenance Chains (B-5).
6. Mesurer le temps passé et les lignes de configuration (B-6).

## Exécutable dans l'environnement de développement actuel

Étapes 1 à 4 du candidat sur un seul hôte : Nix 2.34 et cache.nixos.org sont disponibles. Le second hôte (B-1) et Tekton (B-5) demandent l'infra du PoC.

## Jalon B2 à sec (26/11/2026) : bootstrap et cache signé

Nix est rouvert par le propriétaire pour les binaires statiques et les images distroless, en SLSA Build L3 (spec 1.2). Les deb et les rpm gardent leur chaîne. Prédictions : [resultats/b2-predictions.md](resultats/b2-predictions.md). Résultats : [resultats/b2.md](resultats/b2.md). Script : [b2.sh](b2.sh).

Relevé B3 (26/11/2026, lecture seule) : voie x86_64 depuis les sources pour le stdenv et pour Go : [resultats/b3-voie-x86_64.md](resultats/b3-voie-x86_64.md).

Jalon B4 (26/11/2026, à sec) : sample-app sur nixos-26.05 épinglé sur git (stdenv depuis hex0) : [resultats/b4.md](resultats/b4.md).

Jalon B5 (26/11/2026, à sec) : Go amorcé par gccgo, plus de binaire go.dev dans la fermeture : [resultats/b5.md](resultats/b5.md).

Jalons B6 (chaîne Go construite, stdenv substitué) et B7 (tout depuis hex0) : [resultats/b6.md](resultats/b6.md), [resultats/b7-predictions.md](resultats/b7-predictions.md).

Jalon B7 (26/11/2026) : Go 1.26.10 reconstruit depuis hex0, sans aucun binaire tiers détecté ; gccgo identique bit à bit à cache.nixos.org : [resultats/b7.md](resultats/b7.md).

Jalon B8 (26/11/2026) : cache signé poc-nix-cache-1 rempli depuis B7 ; Go récupéré en 2 s sans construction par un store qui ne fait confiance qu à notre clé : [resultats/b8.md](resultats/b8.md).

Relevé B9 (26/11/2026, lecture) : S3 avec Object Lock et clé du cache dans OpenBao : [resultats/b9-etude-s3-worm.md](resultats/b9-etude-s3-worm.md).

Contrat S3 indépendant de la cible (26/11/2026) : [resultats/b9-contrat-s3.md](resultats/b9-contrat-s3.md) ; contrôle : [b9-conformite-s3.sh](b9-conformite-s3.sh).

Banc B10 (26/11/2026) : contrat joué contre versitygw 1.11.0 en local, conforme au troisième passage (S1 à S9, S8n, V1+, V1 à V3, D0/D1) : [resultats/b10.md](resultats/b10.md).

Banc B11 (26/11/2026) : signature du cache par Transit sur un OpenBao jetable, conforme (clé ed25519 non exportable, signature hors de Nix, audit des empreintes en clair sur un moteur dédié) ; pose sur le cluster à un accord nommé : [resultats/b11.md](resultats/b11.md).

Jalon B12 (26/11/2026) : clé du cache posée dans l'OpenBao du cluster (accord « Oui, pose-les »), moteur `nix-transit/`, clé publique `supply-chain-nix-1` dans [cache/cle-publique-openbao.txt](cache/cle-publique-openbao.txt) ; rien encore signé : [resultats/b12.md](resultats/b12.md).

Jalon B13 (27/11/2026) : premier usage de supply-chain-nix-1 par un jeton fils ponctuel ; copie du cache de B8 re-signée (2 382 narinfo), vérifiée, Go substitué, signatures visibles dans Loki : [resultats/b13.md](resultats/b13.md).

Jalon B14 (27/11/2026) : clé fichier poc-nix-cache-1 détruite (« La retirer ») ; historique vérifiable par sa clé publique ; contrat S3 passé à une clé éphémère : [resultats/b14.md](resultats/b14.md).

Jalon B15 (27/11/2026) : sample-app (binaire statique, web, image) construite depuis hex0, sans graine Rust (web par importNpmLock), dans un store nourri par cache-openbao seul ; reproductible ; fakeroot épinglé sur aa78545f (« Épingler aa78545f ») ; rien signé : [resultats/b15.md](resultats/b15.md).

Jalon B16 (27/11/2026) : sample-app publiée dans cache-openbao (narinfo signés par supply-chain-nix-1) et attestée (provenance SLSA v1 sous DSSE, clé dédiée supply-chain-attestation-1 posée sur le cluster, « Clé dédiée (Recommandé) »), vérifiée aussi par cosign ; aucun niveau SLSA établi (L1 demande une provenance générée automatiquement par la plateforme) : [resultats/b16.md](resultats/b16.md).

Jalon B17 (27/11/2026) : construction complète depuis un commit propre, provenance écrite par le même passage (433 sources, 148 substitutions), NarHash identiques à B15 ; non signée ; L1 tenu en auto-évaluation : [resultats/b17.md](resultats/b17.md).

Jalon B18 (27/11/2026) : sample-app reconstruite en Go 1.26.11 (surcouche, GO-2026-6859 corrigée d'après la fiche officielle ; non scannée, base Grype antérieure), provenance par le passage, non publiée ni signée : [resultats/b18.md](resultats/b18.md).

Jalon B19 (27/11/2026) : image non root (65532:65532, passwd et group, bundle CA), exécutée par podman sans root ; construction de référence au même NarHash ; intermédiaires reproductibles (0 écart sur 801 chemins) : [resultats/b19.md](resultats/b19.md).

Jalon B20 (27/11/2026) : fermeture de construction de B19 publiée dans cache-openbao, sources comprises (917 narinfo signés), provenance de B19 signée ; une construction en store neuf ne refait plus que 3 dérivations (8 s) ; écart : signature de provenance absente de Loki (lignes de 300 Ko) : [resultats/b20.md](resultats/b20.md).

Jalon B21 (27/11/2026) : traefik 3.7.16 construit depuis le commit de son étiquette (af6d927c), Go 1.26.11 de B19, sans tableau de bord (webui/static vide au commit ; l'archive de release porte une interface précompilée) ; 3 dérivations, 203 s, binaire statique reproductible ; non publié ni signé : [resultats/b21.md](resultats/b21.md).
Jalon B22 (27/11/2026) : image distroless non root de traefik (Entrypoint, UID 65532, sans shell ni configuration intégrée) ; 10 dérivations, 204 s ; traefik identique à B21 dans un second store, image reconstruite à l'identique ; requête relayée sous podman sans root et sans capacités ; api.dashboard=false à poser au déploiement, et des points d'entrée explicites (:80 refusé sous podman sans root ; cluster non mesuré) ; non publiée ni signée : [resultats/b22.md](resultats/b22.md).
Jalon B23 (27/11/2026) : archive de release de traefik (forme 2) ouverte en lecture seule : sha256 de GitHub et NAR de nixpkgs conformes, commit af6d927c plus 26 fichiers sous webui/static, dont 3 compilés (JS de 984 Ko sans carte de sources ; les 23 autres copiés de webui/public), 6 entrées git en moins, aucun contenu différent ; absente du fichier de sommes, aucun fichier de signature, attestations en 404 ; sur l'image B22, un fichier /etc/traefik/traefik.yml fait ignorer tous les drapeaux et une variable est ignorée dès qu'un drapeau est passé (mesuré) ; rien construit ni publié : [resultats/b23.md](resultats/b23.md).
Jalon B24 (27/11/2026) : inventaire à sec de la forme 3 (« l'application complète entièrement compilée par nix ») : vite build n'a que deux natifs, rolldown 1.2.6 et lightningcss 1.33.0, en Rust ; Node déjà dans cache-openbao (0 dérivation) ; rustc 1.95 de nixpkgs amorcé par une graine binaire ; mrustc 0.12.0 va jusqu'à rustc 1.90 (Guix), et oxc (rolldown) exige 1.96, soit au moins 6 versions après 1.90 ; récupérateur de yarn-berry en Rust ; esbuild (Go) en 3 dérivations comme autre voie ; rien construit : [resultats/b24.md](resultats/b24.md).
Jalon B25 (27/11/2026) : contrôle intermédiaire de la voie A (rustc 1.97 de nixpkgs, à graine binaire) : liaison de rolldown compilée ici, yarn 4.18.0 vérifié, aucun paquet natif installé ; vite redonne à l'octet les 3 fichiers compilés de l'archive de release ; traefik complet sert /dashboard/ en 200 ; lightningcss non requise (sortie non comparée) ; vite exécute du wasm compilé en amont (base64 dans le JS), et yarn.js comme le Node du cache en portent aussi ; fetchCargoVendor tire une seconde graine (rust 1.95) : [resultats/b25.md](resultats/b25.md).
Jalon B26 (28/11/2026) : premier maillon de la chaîne Rust sans graine : rustc 1.90.0 et cargo construits par mrustc (recette transcrite de Guix), en trois passages (garde de disque, puis MINICARGO_DEFER_CODEGEN de ma recette) ; rustc 1.90.0-stable-mrustc, fermeture d'exécution de 12 chemins sans graine : [resultats/b26.md](resultats/b26.md).
Jalon B27 (28/11/2026) : règle « Oui tout wasm » ; témoin d'exécution par préchargement : 2 modules wasm exécutés (libzip de yarn, es-module-lexer de vite) ; inventaire et voies par élément : [resultats/b27.md](resultats/b27.md).
Jalon B28 (28/11/2026) : installation sans yarn (661 archives npm par curl, 688 emplacements relevés une fois) : arbre égal à celui de yarn hors correctifs patch:, interface identique à l'octet, plus de yarn.js dans la fermeture, 1 seul wasm exécuté : [resultats/b28.md](resultats/b28.md).
Jalon B29 (28/11/2026) : es-module-lexer 2.3.1 recompilé par le clang wasm32 de nixpkgs (sans emscripten, 0 import) ; tout wasm amont retiré des archives npm par une dérivation de nettoyage ; interface identique à l'octet, seul wasm exécuté = le nôtre : [resultats/b29.md](resultats/b29.md).
Jalon B30 (28/11/2026) : Node 24.22.3 sans wasm d'amont (--without-amaro, undici.js à nous avec llhttp recompilé, chargé à l'exécution) : 0 en-tête wasm dans le binaire, 5 527 tests passés, fetch() en service, interface identique à l'octet avec ce Node : [resultats/b30.md](resultats/b30.md).
Jalon B31 (28/11/2026) : maillon rustc et cargo 1.91.1, construits par notre rustc 1.90 (recette nixpkgs surchargée, vendor nettoyé, amorce réduite à std, CVE-2026-5223 sans tests), sans graine : [resultats/b31.md](resultats/b31.md).
Jalon B32 (28/11/2026) : maillons rustc et cargo 1.92.0 à 1.96.1, chacun construit par le précédent, sans graine (sans rustc-dev, avertissements non bloquants dès 1.92, correctifs CVE de cargo seulement avant 1.96) ; fermeture d'exécution de rustc 1.96.1 : 12 chemins, 0 graine, 0 mrustc : [resultats/b32.md](resultats/b32.md).
Jalon B33 (28/11/2026) : traefik 3.7.16 complet, entièrement compilé par Nix depuis hex0 (Go 1.26.11, liaisons par notre rustc 1.96.1, Node sans wasm d'amont, seul wasm exécuté = le nôtre) ; interface identique à B25, /dashboard/ 200 sans api.dashboard=false sous podman sans root (65532, sans capacités), image reproductible : [resultats/b33.md](resultats/b33.md).
Jalon B34 (28/11/2026) : crates vendues des deux liaisons nettoyées de leur code précompilé (25 et 2 815 fichiers retirés, 3 `node-*.lib` de napi-build vidés) ; `.node`, interface et binaire traefik identiques à B33, image reproductible ; constat : 1 028 binaires restent dans la source nettoyée de rustc (motif de B31) : [resultats/b34.md](resultats/b34.md).
Jalon B35 (28/11/2026) : chaîne Rust sans graine (mrustc → 1.96.1) publiée dans cache-openbao, fermeture de construction et sources comprises (159 narinfo neufs signés par supply-chain-nix-1, 7,4 G + 4 sources), existants inchangés ; un store vide n'a plus aucun rustc à construire ; pas de provenance (store d'itération) : [resultats/b35.md](resultats/b35.md).
Jalon B36 (30/11/2026) : passage de référence de l'image de traefik dans un store neuf, par b17.sh (91 dérivations construites, 0 rustc ni cargo, chaîne Rust substituée depuis cache-openbao) ; les 5 sorties (deux liaisons, interface, traefik, image) ont les mêmes NarHash que dans nix-b25 ; provenance écrite par le passage (303 533 octets, 490 FOD), non signée ; passage 1 tué par systemd-oomd, passage 2 avec max-jobs 2 et cores 6 : [resultats/b36.md](resultats/b36.md).
Jalon B37 (30/11/2026) : image de traefik publiée dans cache-openbao depuis nix-b36, avec toute sa fermeture de construction (135 narinfo neufs signés par supply-chain-nix-1, 3,9 G, 3 461 → 3 596, existants inchangés ; 2 545 sorties sur 2 545 dans le cache) et la provenance de B36 signée telle quelle par supply-chain-attestation-1 ; banc jetable en vraie grandeur d'abord ; les 5 sujets correspondent aux narinfo, Loki voit les deux signatures, lignes d'audit de 406 000 octets (requête et réponse) ; un store vide n'a rien à construire : [resultats/b37.md](resultats/b37.md).
Jalon B38 (30/11-01/12/2026) : traefik entièrement compilé par Nix tourne dans le cluster (choix « A : espace neuf », puis « sc-build ») : image OCI produite par Nix (attribut imageOci, manifeste aaebc3ab… sujet de la provenance signée), publiée dans cache-openbao, poussée dans Zot par digest (nix/traefik, sans étiquette), pod essais-nix/traefik-nix tiré par digest, tableau de bord identique à webuiFinale, retiré ensuite à la demande du propriétaire ; provenance vérifiée sur l'hôte et reliée à celle de B37 ; Zot injoignable depuis sc-stockage (127.0.1.1) : [resultats/b38.md](resultats/b38.md).
