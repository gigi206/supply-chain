# closure: a Hermeto replacement, in Go

**Prototype** of the supply-chain platform (evaluation documents, in French: [state in force](../etat-en-vigueur.md),
[feasibility](../faisabilite-go.md), [first-pass verdicts](../verdicts-prototype.md), [second-pass predictions](../predictions-suite.md)
and [verdicts](../verdicts-suite.md)). The frozen Python prototype `fermer.py` (`2c396824`) is the oracle of part R.

One binary, **no third-party dependency**: the Go 1.27 standard library only (`go.mod` has no `require`). It builds offline:

```bash
GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod go build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' -o closure ./cmd/closure
```

`-buildvcs=false`: from a git worktree, Go looks for a `.git` directory, skips the worktree's `.git` file and stamps the
revision of the parent repository; without the flag the binary depends on an unrelated checkout.

## What it does

| Part | Subcommand | Role |
|---|---|---|
| R | `fetch` | reads the lockfiles, downloads (https, reviewed hosts, redirects included), **checks every file against the lockfile before writing it**, refuses what is missing or does not match its digest |
| R | `propose` | supplement to review for entries without a digest (trust on first use, said as such) |
| S | (in `fetch`) | `bom.json` (CycloneDX 1.6) and `bom.spdx.json` (SPDX 2.3): components, **edges**, **scope** when the lockfile states it, **declared licenses** read in the verified archives |
| E | `env`, `inject`, `unpack` | offline build environment: variables and settings (Go, npm, pnpm, pip, cargo, bundler, Maven, NuGet, meson, CMake, git, apt, dnf), cargo vendor directory, dnf repodata, npm and yarn 1 lockfiles rewritten to the closure, git repositories served |
| — | `read` | read-only parse of the lockfiles (entries and edges), no network |

```bash
closure fetch <sources> <output> '[{"type": "gomod"}, {"type": "npm", "path": "web"}]' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir] [--hermeto-proxies] [--hermeto-config f.yaml]
closure propose <sources> '<packages>' [--cache dir]
closure env <output> <work-dir> [--format sh|json]       # writes <work-dir>/closure.env
closure inject <output> <sources> '<packages>'           # npm and yarn 1 lockfiles rewritten in place, originals kept (.before-closure)
closure unpack <output> <dir>                            # bare git repositories; prints the path of the git configuration
closure read <sources> '<packages>'
```

Exit codes of `fetch`: 0 complete closure, 2 refusals (the closure written holds only verified files), 1 global refusal
(unreadable lockfile, output not empty…), 64 usage.

**Types** (23 names: 21 formats, `x-uv` and `x-maven` being aliases): `gomod`, `npm`, `pnpm`, `yarn` (1 and 2+), `cargo`, `pip`, `uv`/`x-uv`, `bundler`, `maven`/`x-maven`
(maven-lockfile), `generic` (artifacts.lock.yaml), `rpm` (rpms.lock.yaml), `deb` (debs.lock.yaml, below), and beyond Hermeto:
`composer`, `conan`, `meson`, `cmake`, `git-submodules`, `poetry`, `pipfile`, `gradle`, `nuget`.

**Rules kept** (those of `fermer.py`): no code of the project or of a dependency is run. Since December 2026 the real
binary of each manager downloads (go, npm, pnpm, cargo, yarn, pip, gem, mvn; ADR 0009, table of the managers); the other types
are fetched by closure itself. For git, only `/usr/bin/git` (or `CLOSURE_GIT`, absolute path) is used, without the workstation's configuration, without hooks, over https,
at a full commit, every object re-read and its name recomputed; nothing is written before it is verified; an entry without a
strong digest is refused unless a reviewed supplement gives one. The **cache** (`--cache`) is read-only and not trusted: every
file read from it passes the same checks as a received file. **Registry proxies** (`--hermeto-proxies`, `--hermeto-config f`;
owner's decision « (a') Sur option », 07/12/2026): `closure fetch` reads the façade's `HERMETO_<MANAGER>__PROXY_URL`,
`__PROXY_LOGIN` and `__PROXY_PASSWORD`, and with `--hermeto-config` the proxy sections of a file in Hermeto's format (the
variables win; the `closure` section, unknown keys and `gomod.environment_variables` are logged as ignored). Without these
options nothing is read. Plan, rules and credentials are the façade's (`internal/regproxy`, below); closure's own SBOMs carry no
proxy mark, in `closure fetch` as in the façade (only Hermeto's `bom.json` does).

### deb

Hermeto has no deb backend. The lockfile pins each repository by the SHA-256 of its `InRelease` (a dated snapshot), and each
package by its pool path, size and SHA-256:

```yaml
lockfileVersion: 1
lockfileVendor: debian
repositories:
- id: debian
  url: https://snapshot.debian.org/archive/debian/20261105T000000Z
  suite: trixie
  components: main
  architectures: amd64
  inrelease: sha256:0584fba32e13e0ab8285fb16c27adea1ec03a73669c18702821094fd6ca86675
packages:
- repository: debian
  name: autoconf
  version: '2.72-3.1'
  architecture: all
  filename: pool/main/a/autoconf/autoconf_2.72-3.1_all.deb
  checksum: sha256:0de76b647b0afb6c7934999aaefeb463656c147672464a367df1019969e77af3
  size: '494288'
```

`fetch` checks the `InRelease` against the pinned digest, the `Packages.gz` and `Packages.xz` indexes (those it lists, at least one: security, updates and backports have `.xz` alone) against the `InRelease`,
and each package three ways (lockfile digest and size, and its index paragraph). `deps/deb/<id>/` is a partial mirror
(`dists/…`, `by-hash/…`, `pool/…`), the form apt and mmdebstrap read with a `file:` source. Edges come from `Depends` and
`Pre-Depends` (runtime) and satisfied `Recommends` (optional); licenses from machine-readable `copyright` files (DEP-5), mapped
to SPDX only where the Debian short name is unambiguous. `env` writes an apt configuration (`APT_CONFIG`) and the source line
(`CLOSURE_APT_SOURCES`); apt checks the `InRelease` signature again at build time. Decompressing `data.tar.xz` uses a
hand-written xz/LZMA2 decoder (`internal/xz`).

### rpm

Same layout as Hermeto 0.65.1 (`deps/rpm/<arch>/<repoid>/<file>`). After verification, each rpm is named from its own header,
as Hermeto does (namespace from the Vendor tag; qualifiers epoch, arch, repository_id, checksum). Edges come from `Requires`
resolved against `Provides` and file lists (rpm's range rules), rich dependencies evaluated (`and`, `or`, `if`, `unless`,
`else`, `with`, `without`; conditional branches as optional edges). `env` writes the repodata (`primary`, `filelists`, `other`,
`repomd.xml`, as createrepo_c, locations through `xml:base` to the closure, which is not written) and a `closure.repo` per
architecture (`gpgcheck = 1`); `CLOSURE_DNF_REPOSDIR` names the directories.

### Names, distribution and source packages (deb, rpm)

Scanners look up Debian and Red Hat advisories by package name, distribution and source package. A deb or rpm component is therefore
named without its namespace, in every SBOM.

- **deb**: `distro` is `<vendor>-<version>`, from the `Version` of the verified `InRelease` when its `Origin` is the vendor (`debian-13`,
  `ubuntu-24.04`); `upstream` is the source package of the index, when it differs. Backports state no version and take the one of the release they
  extend, when the same lockfile has it (`trixie` for `trixie-backports`); sid is `debian-unstable`, testing goes by its codename. Otherwise `distro` stays the suite,
  the SBOM carries `supply-chain:distribution-unknown` and the log says so: a scanner then finds nothing, often silently.
- **rpm**: `upstream` is the source rpm of the verified header, in the tool's own SBOMs only; the hermeto facade keeps Hermeto's purls. The
  distribution is not written: give it to the scanner (`grype sbom:… --distro rockylinux:9.7`).

The SPDX root is named `<directory> (sources)`: Grype 0.104.1 drops the advisories of a package that has the root's name.

### Konflux: the hermeto command line

Called as `hermeto` (or `closure hermeto …`), the binary takes Hermeto's command line, as Konflux's
`prefetch-dependencies` task drives it through konflux-build-cli: `--version`; `[--log-level L] [--mode M]
[--config-file F] fetch-deps PKG --sbom-output-type spdx|cyclonedx --source S --output O`; `generate-env O
--for-output-dir M --output F` (`.env`, `.sh`, `.json`); `inject-files O --for-output-dir M`. `fetch`, `env` and `inject`
are unchanged: the front-end (`internal/hermeto`) calls them.

- **fetch-deps** reads PKG as Hermeto does (bare type, object, list, `{"packages", "flags"}`; unknown keys refused), runs the
  verified closure into `O`, renames the tool's SBOMs to `closure.bom.cdx.json` and `closure.bom.spdx.json`, and writes
  `O/bom.json` in Hermeto's shape for mobster (`hermeto:found_by` marker byte for byte, empty-named SPDX root, one purl per
  package; tool name "closure"). Each component is annotated with the Hermeto backend of the packages that gave it (chapter
  C2, owner's choice "SPDX + CycloneDX", 06/12/2026; `../cadrage-c6-c2.md`): `npm`, `pnpm`, `yarn` or `yarn-classic`, `pip`,
  `generic` (maven artifacts of artifacts.lock.yaml included), `experimental:x-maven`, …, sorted, one per backend; an entry
  derived after reading (Go modules, crates, rpm) takes the backend of its purl type. In SPDX, one package annotation per
  backend (annotator `Tool: closure:backend`); in CycloneDX, a top-level `annotations` block right after `bomFormat`, one
  per backend with its subjects (bom-ref) sorted, annotator closure (a component, not Hermeto's organisation), timestamp
  `SOURCE_DATE_EPOCH` or the run's time, as for the SPDX. mobster and konflux-build-cli do not read it. It writes the rpm repodata with relative locations, prepares the environment once (`env`
  without rpm, `inject` on copies of the lockfiles) and stores it in `O/.build-config.json` with the output directory
  replaced by `${output_dir}`. A binary or compressed file holding the output directory refuses the run. Generic
  artifacts, maven ones included, also get Hermeto's path, `deps/generic/<name>` (hard links), which Containerfiles read
  literally: the lockfile's `filename` (subpath kept) or the last name of the address. A name that is empty, absolute, holds
  `..` or is given twice refuses the run before anything is fetched, as Hermeto does.
- **generate-env** and **inject-files** only read `.build-config.json`: they replace `${output_dir}` by `--for-output-dir`
  (literally, once), write the variables (shell quoting of Python's `shlex.quote`, JSON list of `{name, value}`) or the
  files, and `deps/rpm/<arch>/repos.d/hermeto.repo` (`baseurl`, `gpgcheck = 1`, the input's `options.dnf` first).
- **Supplement and settings**: a package's supplement is `closure-supplement.json` next to its lockfile, in the sources;
  the reviewed settings are the `closure:` section of `--config-file`, never in the sources (owner's decisions, 04/12/2026).
- **Yarn 2+** (owner's decisions of 04/12/2026 and, for the real registry, of 07/12/2026: `../cadrage-yarn-registre.md`): the
  real yarn downloads, in `closure fetch` as in the hermeto front-end (`internal/closure/yarn.go`). Gates before yarn runs at
  all, in the core too: `yarn.lock` read as YAML, every entry's resolution in an exact form (`npm:` without suffix,
  `workspace:`, yarn's built-in `patch:`), anything else refused (`exec:`, git, http, `file:`, `portal:`, `link:`, patch files,
  `__archiveUrl`, unreadable entries); `.yarnrc.yml` keys from an allow-list (no plugins, `yarnPath`, registries,
  `injectEnvironmentFiles`…); `packageManager` pinning yarn 4. yarn then runs on a disposable copy, its settings in a file whose
  name is drawn at random for each run (`YARN_RC_FILENAME`: no settings file of a parent directory is read, YP5 to YP7), `YARN_IGNORE_PATH`,
  `COREPACK_ENV_FILE=0`, no environment file, an emptied environment and a new `HOME`, the `scripts` key removed from every
  `package.json` of the copy, `install --immutable --mode skip-build` (or `workspaces focus <names>` with the `workspaces`
  option), scripts and constraints off, `checksumBehavior: throw`, the registry of the yarn proxy or
  `https://registry.yarnpkg.com`, TLS by `NODE_USE_SYSTEM_CA=1` and the caller's `SSL_CERT_FILE`. yarn follows redirects and
  ignores the reviewed host list (named gap). Every zip of yarn's cache is controlled before anything enters, all or nothing:
  a `yarn.lock` checksum (the zip's sha512), or, for a conditional package without checksum, its archive fetched by closure's
  own client, checked against the reviewed supplement, holding exactly the same files as the zip; anything else is refused.
  The closure is `deps/yarn/cache` (Hermeto's form); conditional packages yarn did not cache stay in the SBOM without file,
  digest nor license. The build gets Hermeto's four variables (`YARN_GLOBAL_FOLDER` on `deps/yarn`, mirror on), from
  `closure env` too. Canaries and witnesses: `../banc/yarn_canaris.sh`, `yarn_temoins.sh`, `yarn_parents.sh`, `yarn_projet.sh`.
  **Workspaces** (chapter yarn 2+ workspaces, owner's answers of 06/12/2026; `../cadrage-yarn-workspaces.md`): projects with
  workspaces and the `workspaces` option are served, as by Hermeto. `enableScripts: false` does not cover the scripts of the
  project's own workspaces (measured), hence the removal of the `scripts` keys; `--mode skip-build` stays on `install`. Option
  names must have the form of a package name and not start with `-` or `.` (code 4); an unknown name is refused before any
  download (code 5); `null` stands for no option, an empty list is refused (also natively, unlike the oracle). With the
  option, `workspaces focus` has no `--mode skip-build`, and a `dependenciesMeta.<package>.built: true` makes yarn run that
  package's scripts despite `enableScripts: false` (measured): such a project (in `yarn.lock` or `package.json`) is refused
  with the option (code 8). Checked by `../banc/yw_apres.sh` against Hermeto 0.64.0, konflux-build-cli included, and by the
  one-off `../banc/yw_scripts_deps.sh`.
- **gomod by the real go** (owner's decisions of 06/12 and 07/12/2026, `../cadrage-gomod-binaire.md`, ADR 0009 additifs):
  closure no longer downloads Go modules. After its gates (a module required by a `go.mod` without its archive line is refused,
  go is not run), it runs `go mod download -json` alone, the `go` of `PATH` (a link to another binary is refused), on a
  disposable copy of the sources, under `env -i` with `GOTOOLCHAIN=local`, `GOENV=off`, `GOFLAGS` empty, one `GOPROXY` URL,
  `GOVCS=*:off`, `GOSUMDB=off`, `GOAUTH=off`, fresh caches and `HOME` (telemetry off), and `SSL_CERT_FILE` passed on when set; `go version`, written to the log, runs
  under the same environment from a disposable directory, never in the caller's directory or environment
  (go follows the redirects of its `GOPROXY`: proxy.golang.org sends large zips to `storage.googleapis.com`, and a redirect of a
  registry proxy outside its prefix is followed, unlike closure's own client; every file is still checked against `go.sum`);
  up to 5 runs, as Hermeto. Then every `.zip` and `.mod` go wrote is checked (h1) against the sums read before go, every `.info`
  by its `Version` (`Time` and `Origin` unverified); `go.mod`, `go.sum`, `go.work` and `go.work.sum` must be unchanged, and a
  `sumdb/` or any other file refuses. All or nothing per package. go decides the set (as Hermeto: modules of `go.sum` it does
  not download are left out, named in the log); `deps/gomod/pkg/mod/cache/download` holds the `.zip`, `.mod` and `.info`
  files, equal to Hermeto 0.64.0's on go-oras and go-yq. A vendored package: go's archives only feed the `vendor/` comparison,
  nothing is written. `--cache` is not read for gomod.
- **npm by the real npm** (`../cadrage-npm-binaire.md`): npm 10 under node 22 only. closure takes the `node` of `PATH`, follows its links,
  and runs the `npm-cli.js` found at `../lib/node_modules/npm/bin` from there; `CLOSURE_NPM_CLI` (absolute path) replaces that path, for
  a distribution that ships npm apart from node (nixos-26.11: refusal without it, measured, `../cadrage-image-prefetch.md`).
- **bundler by the real gem** (owner's decisions of 11/12/2026, `../cadrage-bundler-binaire.md`): `bundle` is not run (it
  evaluates the Gemfile and switches its own version first). closure reads `Gemfile.lock`, applies the entries' rules, then
  runs `gem fetch <name>:<version>... --platform <p> --no-suggestions --config-file <gemrc>` once per source and platform, in
  series. `gem` of the PATH (or `CLOSURE_GEM`, absolute) and its `ruby` (or `CLOSURE_RUBY`, absolute) are linked alone as
  the whole PATH; only rubygems 4.0 is admitted; a system `/etc/gemrc` refuses the run. The gemrc (0600) holds the only
  source, the bundler proxy's prefix with its credentials escaped byte by byte, never on the command line; new HOME,
  GEM_HOME, GEM_PATH, GEM_SPEC_CACHE and XDG_* per run. Under credentials, the first run carries one gem, and no run goes
  with them after a failure. Only the expected files are taken (another file refuses the run), each checked against its
  digests and written under `deps/gem` with the lockfile's address. An URL holding `@` is never shown. `--cache` is not
  read for bundler. Named gaps: an absolute redirection to any https host is followed (without credentials); a 401 or 403
  on an index or a spec in the middle of a run lets up to 2 requests per remaining gem go with the credentials; about 10 s
  per run (the index). The façade leaves the platform gems out, as Hermeto does.
- **yarn 1 by the real yarn** (owner's decisions of 11/12/2026, `../cadrage-yarn1-binaire.md`, `../verdicts-yarn1-binaire.md`):
  for a `yarn.lock` v1, yarn 1.22.22 downloads the registry and https archives, once, into its offline mirror; closure no
  longer downloads them. Gates before yarn: the entries' rules (supplement, reviewed list, addresses; an entry left without a
  strong digest refuses the package before yarn), two addresses under one mirror name refused (an npm alias admitted), and no
  ancestor directory of yarn's copy whose `package.json` or `yarn.json` has a `workspaces` key (yarn would take it as the root of
  the project and write outside the copy: decision « Refuser l'ancêtre »; place the output elsewhere). Git entries are cloned by
  closure as before; `git archive` of the commit is put into the mirror under the name yarn reads, so that yarn runs neither git
  nor the nested install of a repository with a `prepare` script. yarn runs on a disposable copy under `<output>/.tmp-yarn1`
  (manifests without `scripts`, `yarn.lock`, file: archives; no `.yarnrc`, `.npmrc` nor `.yarn/`) as `node <corepack.js>
  yarn@1.22.22 install --disable-pnp --ignore-engines --no-default-rc --non-interactive --frozen-lockfile --ignore-scripts
  --cache-folder`, node from `FindNode`, corepack.js beside it or `CLOSURE_COREPACK` (absolute), version probed first; whole
  environment: PATH = node's directory, new HOME, the caller's `COREPACK_HOME` (or corepack's default) with network, project spec
  and `.corepack.env` off, `YARN_IGNORE_PATH`, `YARN_IGNORE_SCRIPTS`, `YARN_CACHE_FOLDER`, the mirror, `NODE_USE_SYSTEM_CA=1` and
  the caller's `SSL_CERT_FILE`. After yarn: `yarn.lock` unchanged, every mirror file expected and verified (registry and https by
  their digests, git equal to closure's archive), none missing; then written where closure wrote them before (`deps/npm`,
  `deps/npm-url`, unchanged form, `inject` and part E). All or nothing per package. No proxy for yarn 1, as Hermeto; `--cache` not
  read. Named gaps: yarn follows redirections outside the reviewed list; it extracts `node_modules` in the copy, unused; at build
  time a git dependency with `prepare` served by closure would be cloned by yarn with its nested install (N); the git archive of
  a refused package stays in `deps/git`; a failed corepack leaves an empty temporary directory in `COREPACK_HOME`.
- **Maven by the real mvn** (owner's decisions of 14/12/2026, `../cadrage-maven-binaire.md`, `../verdicts-maven-binaire.md`):
  for a maven-lockfile `lockfile.json` (types `maven` and `x-maven`), Maven 3.10 downloads the https files of the lockfile and
  their derived `.pom` (one per `.jar` missing its `.pom`, digest from the reviewed supplement), once per package, with
  `maven-dependency-plugin` 3.11.0 pinned: its 219 files are listed in `internal/closure/maven-plugin.sha256` (embedded, equal to
  `banc/maven-greffon.sha256`), copied from `CLOSURE_MAVEN_PLUGINS` (absolute path of a repository holding them) and controlled
  before use. Generic (`artifacts.lock.yaml`) and Gradle entries stay with closure's client. Gates before mvn: the entries'
  rules (supplement, reviewed list), a SHA-256 for every expected file, coordinates of `[A-Za-z0-9._-]` equal to the address
  (no `${…}`, range, `LATEST`, `RELEASE` nor `-SNAPSHOT`: Maven would resolve or interpolate them), one repository base per
  package, a base without `$`, blank, `<`, `>` nor `&`, paths shared with another entry (chapter C13), and an output path without
  blank, comma, `$`, quote, backslash, backquote nor control character (bin/mvn does not quote `MAVEN_OPTS`; the tail is a comma
  list). mvn runs in `<output>/.tmp-maven` (0700, removed after) on a synthetic reactor written by closure (pom modules, one
  dependency per file with the exclusion `*:*`, the k-th version of a coordinate in module k, an empty `.mvn` at its root) with a
  `settings.xml` of one mirror (`mirrorOf *`) to the base, a fresh local repository, the plugin as `maven.repo.local.tail`, the
  trusted checksums of every expected file and of the plugin (`failIfMissing`), the prefix filter off, and
  `org.apache.maven.plugins:maven-dependency-plugin:3.11.0:resolve`. mvn: `CLOSURE_MAVEN` (absolute) or the PATH's, resolved, it
  must be `bin/mvn` of an `apache-maven-*` directory (mise's shim refused); Java: `JAVA_HOME/bin/java` or the PATH's `java`;
  probe `mvn -v` first (in a directory holding an empty `.mvn`), Maven 3.10 only. Whole environment: PATH = mvn's and java's
  directories, `/usr/bin`, `/bin`; new HOME; `MAVEN_SKIP_RC=1`; `MAVEN_BASEDIR` on the project; `MAVEN_OPTS=-Duser.home=<HOME>`
  (Java takes `user.home` from the accounts base, and Maven reads `<user.home>/.m2/extensions.xml`); `JAVA_HOME` when set;
  nothing else. After mvn: the local repository holds only the expected `.jar` and `.pom`, their `.sha1`/`.md5` and
  `_remote.repositories`; every expected file is there or in the plugin's copy, verified by `digest.Verify`; then written where
  closure wrote it before (`deps/maven`, same address, proof and PURLs; part E unchanged). All or nothing per package. No proxy
  nor credentials for Maven, as Hermeto; `--cache` not read. Named gaps: Java follows redirections without closure's check (N);
  `SSL_CERT_FILE` is not read (the JDK's store); files shared with the plugin come from its pull, not from the lockfile's
  repository; `lockFileVersion` 2 not measured with mvn.
- **Registry proxy** (owner's decisions "Les honorer", "Oui, le mandataire", then "Oui, phase 2", 04/12/2026; ADR 0009 additifs):
  `HERMETO_<MANAGER>__PROXY_URL` (case-insensitive, wins over `<manager>.proxy_url` of `--config-file`; `goproxy_url` moves to
  gomod), set by konflux-build-cli for all seven managers whatever the request; the proxy of a manager not requested, and the
  variable of a manager Hermeto does not know, are ignored, as in Hermeto. For npm, pnpm, yarn 2+ and bundler, the registry's URLs (`registry.npmjs.org`,
  `registry.yarnpkg.com`, `rubygems.org`) are fetched from the proxy URL plus the request path (Hermeto's
  `patch_url_to_point_to_proxy`, Nexus or Artifactory layout); the recorded URLs stay the registry's, every file is checked
  against the lockfile as without the proxy, there is no fallback to the registry, and a redirect must stay under the
  proxy's prefix. Only that origin and path prefix are accepted, and only as the target of a rewritten registry URL (a URL
  the sources give under it is refused), https only (Hermeto also takes http), no credentials in
  the URL. A gomod value is one URL, or a canonical list (`https://proxy.golang.org`, `direct`) meaning no proxy; it becomes
  the `GOPROXY` of the real go (below). Two
  requested managers sharing a registry host must agree. yarn 1 takes no proxy, as in Hermeto. `bom.json` carries
  Hermeto's mark (CycloneDX `externalReferences` `distribution` / `proxy URL`, SPDX `sourceInfo`).
  **pip** (phase 2): the index `https://pypi.org/simple/<rest>` is read at `<proxy><rest>` (other pypi.org URLs are refused);
  the file links it gives (PEP 691 JSON; relative on Nexus, `../../packages/…`) are resolved against the index URL actually
  requested and admitted only on the proxy's origin under its files prefix (the proxy path without its final `simple/`), and
  only as links given by the index (`network.Proxied.Resolve`); the lockfile digest is still required; `closure.json` records
  the proxy's file URL, `bom.json` none (`downloadLocation` `NOASSERTION`, as Hermeto). Direct URL requirements stay direct,
  as in Hermeto (logged). **cargo**: `https://static.crates.io/crates/<n>/<n>-<v>.crate` is fetched through the `dl` of the
  proxy's `config.json`, read at the first crate; `dl` must have the proxy's host and port and stay under its path; requests
  always go in https to the proxy's origin (an http `dl`, as Nexus gives behind a TLS terminator without
  `X-Forwarded-Proto`, is logged); markers `{crate}`, `{version}`, `{prefix}`, `{lowerprefix}`; `{sha256-checksum}` refused;
  the cargo mark ends with `/`, as Hermeto's. The crates of a pip request's sdists go through the cargo proxy, as in
  Hermeto. Bench: `../banc/nexus_capture.sh` (real Nexus 3.94.0, once) and `../banc/konflux_mandataire.sh` (its captures,
  offline).
- **Proxy credentials** (chapter « mandataires », `../cadrage-mandataires-identifiants.md`; owner's decisions of 07/12/2026):
  `HERMETO_<MANAGER>__PROXY_LOGIN` and `__PROXY_PASSWORD` (or `<manager>.proxy_login` and `proxy_password`; the variable
  wins), with Hermeto's rules for every manager (both or none, a proxy URL required) and no `:` in the login for every
  manager (stricter than Hermeto for gomod, yarn and cargo). Kept for each requested manager and for the proxy it goes
  through (cargo's for pip); ignored for a manager not requested, and for yarn 1, as its proxy. Two managers sharing a
  registry host must have the same credentials. They are never logged, never written in `closure.json`, the SBOMs or the
  refusals, and never passed as an argument. **npm**: in npm's own settings file (0600). **yarn 2+**: `npmAlwaysAuth` and
  `npmAuthIdent` in base64 in closure's settings file for yarn (0600; Hermeto writes the clear form, which yarn reads wrong
  when the password holds `${`). **gomod**: a `netrc` file (0600) read by go under `GOAUTH=netrc`, `machine` being the host
  and port of the proxy; a blank in the login or the password, and credentials with a canonical `GOPROXY`, are refused; go
  is not run again after a `401 Unauthorized` or `403 Forbidden` (Hermeto runs it up to 5 times). **bundler**: gem's own gemrc
  (above). **pip, pnpm,
  cargo, yarn 2+'s conditional entries**: closure's client sends `Authorization: Basic …` under the proxy's prefixes only
  (pip: its index and the files under its files prefix, never a file fetched directly, unlike Hermeto; cargo: `config.json`
  and the crates under `dl`, a header where Hermeto uses cargo's token), until the chapter giving each manager its real
  binary; two nested prefixes with other credentials are refused; after a `401` or `403` answered to credentials, the
  client sends nothing more with them in the run (a wrong password on a real account; a `403` may also be one artifact
  refused by a policy: each request not sent names the URL and the code that stopped it). A proxy URL holding `@` is never
  shown in a refusal or the log. Prices, measured on go 1.27.3 and yarn 4.18.0: go sends
  the credentials to every path of the proxy's host and port, and again after a redirect to the same host name on another
  port; yarn sends them to the registry only.
- **Refused, by name**: pnpm entries outside the npm registry (tarball, git, directory), x-uv (the tool writes no uv settings), rpm `options.ssl` and architecture filters, bundler binary
  gems, a generic lockfile other than `artifacts.lock.yaml`, `gomod.environment_variables`. Output and mount
  directories must be made of `[A-Za-z0-9._/-]`. `--mode permissive` is run as strict. `CLOSURE_CACHE` names the tool's
  read-only cache (outside Hermeto's contract).
- **Not like Hermeto**: Go components are modules only (Hermeto also lists packages and the standard library); npm
  `package.json` files are not rewritten; exit codes follow Hermeto's numbers for usage (2), input (4), rejection (5) and
  unsupported (8).

## Layout

```
cmd/closure/              the command (subcommands in read.go, fetch.go, env.go)
internal/
  value/                  values read, ordered dictionary (the lockfile order matters, as in Python)
  pyrepr/                 Python's repr() (refusal reasons built like the oracle's)
  format/
    jsonstrict/           ordered JSON, duplicate keys refused; written like Python's json.dumps
    yamlstrict/           port of yaml_strict.py (strict subset, everything else refused)
    tomlstrict/           strict TOML (Cargo.lock, uv.lock, poetry.lock, pyproject.toml, Cargo.toml)
    inistrict/            strict configparser (meson .wrap, .gitmodules)
    xmltree/              XML tree (Gradle, POM, nuspec), DTD refused
  xz/                     xz container and LZMA2 decoder, every integrity field checked
  common/                 entry, refusal, digests, PURL, merge, paths (Python's realpath), urlsplit
  lockfiles/              one reader per format: entries, edges, heads; registry.go lists the 24 types
  network/                https client limited to the reviewed hosts, redirects checked; read-only cache
  regproxy/               registry proxies and their credentials, shared by closure fetch and the hermeto front-end
  digest/                 hashes, Go's h1, NuGet without repository signature
  gitrepo/                git objects re-read, shallow bare repository as a USTAR tar equal byte for byte to the oracle's
  debian/                 deb822, InRelease, dpkg version order, relations, .deb (ar), DEP-5 copyright
  rpm/                    rpm headers, rpmvercmp, dependency ranges, rich dependencies, edges, repodata
  closure/                part R: before (reading, PyPI, Gradle, npm flat), sources (one download per type), git, after
                          (hidden crates, conan, go.mod, vendor/), deb, rpm, fetch (sequence, closure.json), propose
  licenses/               declared licenses: package.json, Cargo.toml, METADATA/PKG-INFO, gem, POM, nuspec, rpm header, DEP-5
  sbom/                   part S: model (components + edges, scope, licenses), CycloneDX 1.6, SPDX 2.3, SPDX license list
  hermeto/                Hermeto's command line for Konflux (fetch-deps, generate-env, inject-files), on top of the tool
  environment/            part E: env, cargo vendor, Maven settings, nuget.config, meson cache, CMake FetchContent declarations, apt, dnf, npm/yarn 1 injection
bench/probe-{yaml,toml,ini,xz} probes of the differential benches (outside the product)
```

## Not covered, or not like the oracle

- **gomod**: not like the oracle by design (owner's decision "go décide", 06/12/2026): the set of modules is go's (Hermeto's), not
  every archive line of `go.sum`, and `.info` files are added (voie médiane); compared to Hermeto 0.64.0 instead
  (`../banc/diff_fermetures.py`).
- **Refusal texts**: the *fact* of refusing equals the oracle wherever it is measured; texts are English (the benches translate
  the oracle's French output with the table drawn from the code, `../banc/traduction.py`), and some differ already in French.
- **xz**: source archives in `.tar.xz` are read (hidden `Cargo.lock` files) with the module's own decoder, as the oracle reads
  them with Python's `lzma`; Debian `data.tar.xz` too. Filters other than LZMA2 (BCJ, delta) are refused.
- **Local paths of `file` entries** (npm `resolved` `file:`, `./`, `../`; yarn 1; uv `path`; poetry `file`): deliberately
  unlike the oracle, which takes them unchecked (owner's decision "Oui, corrige-le", 04/12/2026; `../cadrage-chemins-file.md`).
  The path, relative to its lockfile's directory, must be plain (segments of `[A-Za-z0-9._@+-]`, `.` and `..`; no `~`, `%`,
  backslash, empty segment or absolute path) and stay in the source root, links followed; otherwise the whole read is
  refused. Hermeto refuses a path outside the root too (`PathOutsideRoot`) but takes `~`, `%` and backslashes literally.
  Then the path found must exist, and every digest the lockfile gives must match the file, weak ones included (yarn 1 gives
  sha1 only), without requiring a strong one; a directory is admitted only without a digest, anything else than a file or a
  directory is refused (owner's decision "Entrées file racine", 04/12/2026; `../cadrage-file-racine.md`). Invariant: a digest
  written for a `file` entry has been checked against the bytes in the sources. Neither the oracle nor Hermeto 0.64.0 checks
  existence or digest (measured: code 0 for a missing or altered archive; Hermeto writes no digest for these components).
  poetry's reader keeps no digest for a `file` source: only its absence is refused.
- **Local paths of `local` entries** of uv (`editable`, `directory`, `virtual`), poetry (`directory`), Pipfile (`path`),
  composer (`dist.type` `path`) and bundler (`PATH` `remote`): same form and confinement as `file` entries, same messages,
  deliberately unlike the oracle (owner's decision "Entrées local", 04/12/2026; `../cadrage-local-racine.md`). `.` stays
  admitted (uv root, bundler root gem); an empty or absolute path is refused. Existence is not checked: an absent directory
  stays admitted, as with Hermeto. Composer's `metapackage` marker is not concerned (a Pipfile entry without a path is refused by
  its reader, see below). npm, pnpm,
  yarn and golang confine their own local paths (taken from the root) in their readers. Hermeto 0.64.0 refuses a path outside
  the root for x-uv and bundler; it does not read poetry, Pipfile or composer. A cargo `path` of `Cargo.toml` is not read.
- **Entry forms of Pipfile.lock**: deliberately unlike the oracle, which makes any entry other than `git` or `version` an
  internal (`local`) component, without a URL (owner's decision "Oui pipfile d'abord", 05/12/2026;
  `../cadrage-pipfile-formes.md`). `path` alone (a string) stays `local`. `file` alone, as pipenv writes it, becomes a `url`
  entry for an http(s) URL with a host (downloaded and verified, as poetry's and uv's), a `file` entry otherwise (confined,
  checked and verified as above; a `file://` URL is refused by its form); several digests of one algorithm are refused, as
  pip does for a URL. Any other form (another VCS such as `hg`, `{}`, `markers` or `index` alone, `file` with `path`) refuses
  the read: "unexpected form". The `git` and `version` branches are unchanged.
- **`dev` on local entries** of Pipfile (`path` of `develop`), composer (path and `metapackage` of `packages-dev`) and poetry
  (`directory` and `file` of a non-`main` group or `category = "dev"`): they keep their section's `dev` property like the
  other entries of these readers, deliberately unlike the oracle (owner's decision "On corrige d'abord", 05/12/2026;
  `../cadrage-local-dev.md`). In the SBOM the component gets `supply-chain:dev` and the scope `excluded`; a poetry `file`
  entry of a dev group was written `required` before. A production `local` entry still has no scope (`model.go`).
- **`dev` on local packages of npm, pnpm and yarn** taken as dependencies (npm folder linked from `node_modules`, pnpm
  `directory` resolution, yarn 1 `link:` block, yarn 2+ `link:`, `portal:` and `file:` directory): they get the `dev` their
  reader computes for its other entries (npm's `dev` flag, `!serving`, `!prod`), deliberately unlike the oracle (owner's
  decision "On traite d'abord tous les autres", 05/12/2026; `../cadrage-local-dev-js.md`). The root, workspaces and pnpm
  importers never do, except, with the yarn 2+ `workspaces` option, a workspace the option leaves out that only
  devDependencies reach: it gets `dev`, as in Hermeto (owner's answer "Suivre Hermeto", 06/12/2026). Hermeto 0.64.0 marks such an npm package `cdx:npm:package:development` too. One corpus entry changes
  (react, yarn 1 `link:` in `devDependencies`); `diff_lecteurs.py` counts it as a deliberate gap, not as an equality.
- **Extended generic lockfile, `metadata.version: "closure-1.0"`** (owner's decision "(c) closure-1.0", 05/12/2026;
  `../cadrage-generic.md`): Hermeto's model without `auth`, every key checked, plus optional declared fields per artifact:
  `purl` (with a version; not on a maven artifact), `cpe` (CPE 2.3 formatted string), `license` (SPDX expression) and `scope`
  (`dev` or `build`, giving `excluded`). The component takes the declared PURL, its name and version, the CPE (CycloneDX
  `cpe`, SPDX `SECURITY`/`cpe23Type`) and `supply-chain:declared-identity=true`: only the digest is checked, never the identity.
  Versions 1.0, 1.1 and 2.0 keep the oracle's reading, except for the three points below (`artifacts` required, declared
  fields refused, maven classifier). Hermeto refuses `closure-1.0` (unknown version), so such a lockfile has no Hermeto
  fallback. The oracle has no such version.
- **artifacts.lock.yaml without an `artifacts` list** (absent, null or not a list, in any version): refused, as Hermeto does
  ("Field required"), where the oracle reads an empty list (owner's decision "Refuser, compté à part", 05/12/2026). A
  misspelt key no longer gives an empty closure with code 0. `diff_lecteurs.py` counts these cases as deliberate gaps.
- **Declared fields outside closure-1.0**: `purl`, `cpe`, `license` or `scope` in a 1.0 to 2.0 lockfile is refused, naming
  closure-1.0 (owner's decision, 05/12/2026); other unknown keys are still ignored there, as the oracle does.
- **Maven classifier in a generic lockfile**: a non-empty `classifier` is a qualifier of the entry and of its PURL
  (`?classifier=sources`), as Hermeto writes it, where the oracle drops it.
- **One deps/ path, several artifacts of artifacts.lock.yaml** (owner's decisions "Tous refusés" and "Refuser les deux",
  05/12/2026; `../cadrage-c13.md`): when artifacts that are not the same (every field read compared) lead to the same path
  (`files/<filename>`, or `maven/<group>/<artifact>/<version>/<file>`), all the entries writing that path are refused before any
  download ("path shared by different artifacts of artifacts.lock.yaml"), whatever their contents, and nothing is written
  there. The oracle, like closure before, kept the first download to arrive (eight at a time), so its output changed from run
  to run. A true duplicate is still written once. For a same `filename`, Hermeto and the hermeto front-end refuse the
  whole lockfile.
- **Subpath of filename kept** (chapter C14, owner's choice "C14", 05/12/2026; `../cadrage-c14.md`): an artifact by address
  is written under `files/<filename>`, the filename cleaned (`a//x.bin` is `a/x.bin`) with its subpath, as Hermeto lays it
  under `deps/generic/`; the oracle keeps only the final name (`fichiers/<name>`), an intended difference. The name and the
  PURL stay the final name, as for Hermeto, and `closure read` does not show the path. Two more refusals before any download,
  across the generic packages of the input: one address given by artifacts with different paths ("address shared by
  different artifacts", Hermeto refuses "Duplicate download_urls"; the read merges such lines, so one refusal may stand for
  two lines), and a path that is also the directory of another (`a` and `a/x.bin`: "path is both a file and a directory";
  Hermeto fails while writing). The hermeto front-end refuses the latter too, maven names included, instead of failing.
- **`lockfile` key of a generic package** (chapter C6, owner's choice "C6 + C2", 06/12/2026; `../cadrage-c6-c2.md`):
  followed by `fetch`, `read` and the hermeto front-end, where the oracle ignores it (an intended difference; before, closure
  read `artifacts.lock.yaml` whatever the key said). The path is relative to the package directory, made of plain segments
  (`[A-Za-z0-9._@+-]`, `.` and `..` included), must stay in the package directory once links are followed, as Hermeto checks,
  and be a regular file; `null` stands for the default. An absolute path is refused, where Hermeto takes it as is, even
  outside the sources; an empty string, a number, a directory are refused (Hermeto crashes on the first two). The front-end
  refuses a faulty form at input (code 4), the rest before anything is fetched (code 5), and two generic packages at one path
  with different lockfiles (code 4), as Hermeto does; `fetch` admits them. The supplement stays in the package directory.
- **Characters under files/** (chapter C14, owner's choice "Tout sauf contrôle", 05/12/2026): a path under `files/` admits any
  character but control characters (Unicode Cc: tab, newline, DEL…) and invalid UTF-8, with no empty, `.` or `..` segment,
  when written and when `closure.json` is read back; `a b/x.bin`, `é/x.bin` or `x(1).bin` are written as Hermeto writes them.
  The other trees (npm, maven, nuget, …) keep the oracle's list (`[A-Za-z0-9@!+._~/-]`), which the oracle applies under its
  `fichiers/` too: an intended difference. Hermeto also admits control characters; closure does not, its outputs and logs
  being read line by line.
- **A path written twice with the same content** (every type): the line of `closure.json` is made under the lock by the first
  writer, every writer adds its PURLs to it, and the address and proof kept are the smallest pair in byte order. The oracle
  keeps those of the first to arrive and can lose the PURLs of a writer arriving just after it (read in its code, not
  observed on it; measured on closure before, 2 runs out of 8). Two different contents for one path outside artifacts.lock.yaml are still decided by the order of
  arrival (refusal "two contents" of the later one).
- **Supplement**: read whole when loaded (an unreadable digest refuses the run), where the oracle refuses the entry concerned.
- **Part E**: meson reads `deps/meson` as its package cache (`MESON_PACKAGE_CACHE_DIR`, each archive checked by meson against
  the wrap's hashes). CMake: `env` writes `FetchContent_Declare` lines (local file, sha256) into `closure.cmake`; CMake reads
  that file only through a cache variable, so the build passes `$CLOSURE_CMAKE_ARGS`; options of the project's own
  declaration are lost. NuGet: `dotnet restore` takes `--configfile $CLOSURE_NUGET_CONFIG`; MSBuild project SDKs
  (`global.json` `msbuild-sdks`) are not in `packages.lock.json` and so not in the closure. pnpm: `env` writes `pnpm_config_registry`
  (a `file:` registry on `deps/npm`, laid out like the registry) and `PNPM_CONFIG_TRUST_LOCKFILE=true`, so pnpm asks for no
  metadata and checks each archive against the lockfile's integrity (pnpm 12.26.0, measured on 04/12/2026); entries outside
  the registry (tarball address, git, directory) are not served. yarn 4 refuses a `file:` registry ("Unsupported protocol"); it is
  served by the hermeto front-end only, by running yarn at prefetch (below). composer, conan and Gradle have no package-manager
  settings (the Maven settings written for Gradle's `deps/maven` are not read by Gradle); their verified files are under
  `deps/`. pip builds from sources need the build backends in `requirements-build.txt` (as with Hermeto).
- **inject**: for npm, the same rewrite as Hermeto 0.64.0 (`resolved` to `file://…`, `integrity` kept); for yarn 1, the
  tool's own choice (Hermeto serves yarn 1 through an offline mirror); served bare git repositories have `HEAD` on a branch at
  the locked commit, for clients that run `git pull` after cloning.
- **Maven scopes in SPDX** (none in CycloneDX): the scope written in the lockfile, plugin trees included; `provided` gives `PROVIDED_DEPENDENCY_OF`,
  `system` gives `BUILD_DEPENDENCY_OF`; the link from the project to a plugin is always `BUILD_DEPENDENCY_OF`.
- **Part S**: Go declares no license (detection belongs to brick 13b); a declared license that is not a valid SPDX expression
  (identifiers checked against the embedded SPDX License List 3.29.0) is kept by name (CycloneDX) or in `licenseComments` (SPDX);
  "test" scope is read only for Maven; pip, generic, conan, Gradle: no edges (their lockfiles carry none).
