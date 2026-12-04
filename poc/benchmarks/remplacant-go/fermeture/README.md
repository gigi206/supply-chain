# closure: a Hermeto replacement, in Go

**Prototype** of the supply-chain platform (evaluation documents, in French: [state in force](../etat-en-vigueur.md),
[feasibility](../faisabilite-go.md), [first-pass verdicts](../verdicts-prototype.md), [second-pass predictions](../predictions-suite.md)
and [verdicts](../verdicts-suite.md)). The frozen Python prototype `fermer.py` (`2c396824`) is the oracle of part R.

One binary, **no third-party dependency**: the Go 1.24 standard library only (`go.mod` has no `require`). It builds offline:

```bash
CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod go build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' -o closure ./cmd/closure
```

`-buildvcs=false`: from a git worktree, Go looks for a `.git` directory, skips the worktree's `.git` file and stamps the
revision of the parent repository; without the flag the binary depends on an unrelated checkout.

## What it does

| Part | Subcommand | Role |
|---|---|---|
| R | `fetch` | reads the lockfiles, downloads (https, reviewed hosts, redirects included), **checks every file against the lockfile before writing it**, refuses what is missing or does not match its digest |
| R | `propose` | supplement to review for entries without a digest (trust on first use, said as such) |
| S | (in `fetch`) | `bom.json` (CycloneDX 1.6) and `bom.spdx.json` (SPDX 2.3): components, **edges**, **scope** when the lockfile states it, **declared licenses** read in the verified archives |
| E | `env`, `inject`, `unpack` | offline build environment: variables and settings (Go, npm, pip, cargo, bundler, Maven, NuGet, meson, CMake, git, apt, dnf), cargo vendor directory, dnf repodata, npm and yarn 1 lockfiles rewritten to the closure, git repositories served |
| — | `read` | read-only parse of the lockfiles (entries and edges), no network |

```bash
closure fetch <sources> <output> '[{"type": "gomod"}, {"type": "npm", "path": "web"}]' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir]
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

**Rules kept** (those of `fermer.py`): no code of the project or of a dependency is run; no package manager is run; only
`/usr/bin/git` (or `CLOSURE_GIT`, absolute path) is used, without the workstation's configuration, without hooks, over https,
at a full commit, every object re-read and its name recomputed; nothing is written before it is verified; an entry without a
strong digest is refused unless a reviewed supplement gives one. The **cache** (`--cache`) is read-only and not trusted: every
file read from it passes the same checks as a received file.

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

`fetch` checks the `InRelease` against the pinned digest, the `Packages.gz` and `Packages.xz` indexes against the `InRelease`,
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
  digest/                 hashes, Go's h1, NuGet without repository signature
  gitrepo/                git objects re-read, shallow bare repository as a USTAR tar equal byte for byte to the oracle's
  debian/                 deb822, InRelease, dpkg version order, relations, .deb (ar), DEP-5 copyright
  rpm/                    rpm headers, rpmvercmp, dependency ranges, rich dependencies, edges, repodata
  closure/                part R: before (reading, PyPI, Gradle, npm flat), sources (one download per type), git, after
                          (hidden crates, conan, go.mod, vendor/), deb, rpm, fetch (sequence, closure.json), propose
  licenses/               declared licenses: package.json, Cargo.toml, METADATA/PKG-INFO, gem, POM, nuspec, rpm header, DEP-5
  sbom/                   part S: model (components + edges, scope, licenses), CycloneDX 1.6, SPDX 2.3, SPDX license list
  environment/            part E: env, cargo vendor, Maven settings, nuget.config, meson cache, CMake FetchContent declarations, apt, dnf, npm/yarn 1 injection
bench/probe-{yaml,toml,ini,xz} probes of the differential benches (outside the product)
```

## Not covered, or not like the oracle

- **Refusal texts**: the *fact* of refusing equals the oracle wherever it is measured; texts are English (the benches translate
  the oracle's French output with the table drawn from the code, `../banc/traduction.py`), and some differ already in French.
- **xz**: source archives in `.tar.xz` are read (hidden `Cargo.lock` files) with the module's own decoder, as the oracle reads
  them with Python's `lzma`; Debian `data.tar.xz` too. Filters other than LZMA2 (BCJ, delta) are refused.
- **Supplement**: read whole when loaded (an unreadable digest refuses the run), where the oracle refuses the entry concerned.
- **Part E**: meson reads `deps/meson` as its package cache (`MESON_PACKAGE_CACHE_DIR`, each archive checked by meson against
  the wrap's hashes). CMake: `env` writes `FetchContent_Declare` lines (local file, sha256) into `closure.cmake`; CMake reads
  that file only through a cache variable, so the build passes `$CLOSURE_CMAKE_ARGS`; options of the project's own
  declaration are lost. NuGet: `dotnet restore` takes `--configfile $CLOSURE_NUGET_CONFIG`; MSBuild project SDKs
  (`global.json` `msbuild-sdks`) are not in `packages.lock.json` and so not in the closure. pnpm 12 and yarn 2+ read
  neither a `file:` registry nor archives named in the lockfile: they need a registry over HTTP, which the tool does not
  provide (measured with a bench registry, `../banc/registre_banc.py`). composer, conan and Gradle have no package-manager
  settings (the Maven settings written for Gradle's `deps/maven` are not read by Gradle); their verified files are under
  `deps/`. pip builds from sources need the build backends in `requirements-build.txt` (as with Hermeto).
- **inject**: for npm, the same rewrite as Hermeto 0.64.0 (`resolved` to `file://…`, `integrity` kept); for yarn 1, the
  tool's own choice (Hermeto serves yarn 1 through an offline mirror); served bare git repositories have `HEAD` on a branch at
  the locked commit, for clients that run `git pull` after cloning.
- **Part S**: Go declares no license (detection belongs to brick 13b); a declared license that is not a valid SPDX expression
  (identifiers checked against the embedded SPDX License List) is kept by name (CycloneDX) or in `licenseComments` (SPDX);
  "test" scope is read only for Maven; pip, generic, conan, Gradle: no edges (their lockfiles carry none).
