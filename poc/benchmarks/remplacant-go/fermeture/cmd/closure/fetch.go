package main

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"time"

	"closure/internal/closure"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/network"
	"closure/internal/regproxy"
	"closure/internal/value"
)

// options extracts --supplement f, --settings f, --wheels, --cache d, --hermeto-proxies and --hermeto-config f from an
// argument list.
type options struct {
	supplement, settings, cache, hermetoConfig string
	wheels, hermetoProxies                     bool
	rest                                       []string
}

func readOptions(args []string) (options, error) {
	var o options
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--wheels":
			o.wheels = true
		case "--hermeto-proxies":
			o.hermetoProxies = true
		case "--supplement", "--settings", "--cache", "--hermeto-config":
			if i+1 >= len(args) {
				return o, fmt.Errorf("%s without a file", args[i])
			}
			switch args[i] {
			case "--supplement":
				o.supplement = args[i+1]
			case "--settings":
				o.settings = args[i+1]
			case "--hermeto-config":
				o.hermetoConfig = args[i+1]
			default:
				o.cache = args[i+1]
			}
			i++
		default:
			o.rest = append(o.rest, args[i])
		}
	}
	return o, nil
}

// spdxDate is SOURCE_DATE_EPOCH when given (reproducible builds), otherwise the clock.
func spdxDate() time.Time {
	if s := os.Getenv("SOURCE_DATE_EPOCH"); s != "" {
		if n, err := strconv.ParseInt(s, 10, 64); err == nil {
			return time.Unix(n, 0).UTC()
		}
	}
	return time.Now().UTC()
}

func refusals(err error) int {
	fmt.Fprintln(os.Stderr, "REFUSED:", err)
	return 1
}

// cmdFetch downloads and checks the closure, writes the SBOMs and closure.json. Exit code 2 if refusals remain.
func cmdFetch(args []string) int {
	o, err := readOptions(args)
	if err != nil || len(o.rest) != 3 {
		fmt.Fprintln(os.Stderr, "usage: closure fetch <sources> <output> '<packages>' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir] [--hermeto-proxies] [--hermeto-config f.yaml]")
		return 64
	}
	src, output := o.rest[0], o.rest[1]
	packages, err := lockfiles.ReadPackages(o.rest[2])
	if err != nil {
		return refusals(err)
	}
	opts := closure.Options{Wheels: o.wheels, Date: spdxDate()}
	if o.supplement != "" {
		if opts.Supplement, err = closure.ReadSupplement(o.supplement); err != nil {
			return refusals(err)
		}
	}
	if o.settings != "" {
		if opts.Settings, err = closure.ReadSettings(o.settings, src); err != nil {
			return refusals(err)
		}
	}
	opts.Log = func(s string) { fmt.Fprintln(os.Stderr, s) }
	// registry proxies and their credentials (chapter « mandataires », owner's decision « (a') Sur option », 07/12/2026): the
	// façade's names, HERMETO_<MANAGER>__PROXY_URL, __PROXY_LOGIN, __PROXY_PASSWORD and Hermeto's file, read only on
	// --hermeto-proxies or --hermeto-config; without them nothing is read. Plan, rules and credentials are the façade's
	// (internal/regproxy). One client, as in the façade: the read-only cache goes in front of opts.Net only, after Wire set
	// opts.YarnNet (yarn 2+'s conditional entries, without the cache: owner's decisions of 07/12/2026).
	logf := func(level, format string, a ...any) {
		s := fmt.Sprintf(format, a...)
		if level != "INFO" {
			s = level + ": " + s
		}
		fmt.Fprintln(os.Stderr, s)
	}
	var byHost map[string]regproxy.Proxy
	var auth map[string]regproxy.Auth
	if o.hermetoProxies || o.hermetoConfig != "" {
		c, err := regproxy.ReadSettings(o.hermetoConfig, logf)
		if err != nil {
			return refusals(err)
		}
		if byHost, err = regproxy.Plan(packages, src, c.Proxies, logf); err != nil {
			return refusals(err)
		}
		if auth, err = regproxy.Credentials(packages, src, c, logf); err != nil {
			return refusals(err)
		}
	}
	client := network.New(opts.Settings.Hosts)
	opts.Net = client
	if err := regproxy.Wire(&opts, client, byHost, auth, packages, src, logf); err != nil {
		return refusals(err)
	}
	if o.cache != "" {
		opts.Net = network.WithCache{Downloader: opts.Net, Dir: o.cache}
	}
	if o.cache != "" && hasGomod(packages) {
		opts.Log("gomod: the cache is not read for gomod, the real go downloads (owner's decision of 07/12/2026)")
	}
	// yarn 2+: yarn downloads from its registry (the yarn proxy, or its default); closure's own client fetches the archives of
	// the conditional entries, without the read-only cache (cadrage-yarn-registre.md)
	if o.cache != "" && hasBerry(src, packages) {
		opts.Log("yarn 2+: the cache is not read for yarn 2+, the real yarn downloads (owner's decision of 07/12/2026)")
	}
	// cargo packages: cargo downloads (the cargo proxy, or crates.io), the cache is not read for them (cadrage-cargo-binaire.md)
	for _, p := range packages {
		if p.Type == "cargo" && o.cache != "" {
			opts.Log("cargo: the cache is not read for cargo packages, the real cargo downloads (owner's decisions of 08/12/2026)")
			break
		}
	}
	// maven-lockfile lockfile.json: the real mvn downloads (cadrage-maven-binaire.md), the cache is not read for these entries
	for _, p := range packages {
		if (p.Type == "maven" || p.Type == "x-maven") && o.cache != "" {
			opts.Log("maven: the cache is not read for lockfile.json packages, the real mvn downloads (owner's decision of 14/12/2026)")
			break
		}
	}
	// package-locks: npm downloads from its registry (the npm proxy, or https://registry.npmjs.org/)
	for _, p := range packages {
		if p.Type == "npm" && o.cache != "" {
			opts.Log("npm: the cache is not read for package-locks, the real npm downloads (owner's decision of 07/12/2026)")
			break
		}
	}
	// pnpm-locks: pnpm downloads into its store (the pnpm proxy, or https://registry.npmjs.org/)
	for _, p := range packages {
		if p.Type == "pnpm" && o.cache != "" {
			opts.Log("pnpm: the cache is not read for pnpm-locks, the real pnpm downloads (owner's decisions of 10/12/2026)")
			break
		}
	}
	// Gemfile.locks: gem downloads (the bundler proxy, or the lockfile's remote), the cache is not read for them
	for _, p := range packages {
		if p.Type == "bundler" && o.cache != "" {
			opts.Log("bundler: the cache is not read for Gemfile.locks, the real gem downloads (owner's decisions of 11/12/2026)")
			break
		}
	}
	// pip's wheels: pip downloads them (cadrage-pip-binaire.md), the cache is not read for them
	for _, p := range packages {
		if p.Type == "pip" && o.cache != "" && o.wheels {
			opts.Log("pip: the cache is not read for wheels, the real pip downloads (owner's decision of 10/12/2026)")
			break
		}
	}
	r, err := closure.Fetch(src, output, packages, opts)
	if err != nil {
		return refusals(err)
	}
	if n, direct := regproxy.Mark(r, byHost); n > 0 || direct > 0 {
		// the marks are Hermeto's bom.json only (the façade's): closure's own SBOMs, already written, carry none
		logf("INFO", "%d components fetched through a registry proxy, %d pip files fetched directly", n, direct)
	}
	totalBytes := 0
	for _, x := range r.F.Files {
		totalBytes += x.Size
	}
	fmt.Printf("%d files, %d bytes, %d components, %d edges, %d refused\n", len(r.F.Files), totalBytes, len(r.Model.Components), len(r.Model.Links), len(r.F.Refusal))
	rs := append([]closure.RefusalPurl(nil), r.F.Refusal...)
	sort.Slice(rs, func(i, j int) bool { return rs[i].Purl+rs[i].Reason < rs[j].Purl+rs[j].Reason })
	for i, x := range rs {
		if i == 20 {
			break
		}
		fmt.Println("REFUSED", x.Purl, x.Reason)
	}
	if len(r.F.Refusal) > 0 {
		return 2
	}
	return 0
}

// hasGomod tells whether a gomod package is requested.
func hasGomod(packages []lockfiles.Package) bool {
	for _, p := range packages {
		if p.Type == "gomod" {
			return true
		}
	}
	return false
}

// hasBerry says whether a package of the request is a yarn 2+ project.
func hasBerry(src string, packages []lockfiles.Package) bool {
	for _, p := range packages {
		if p.Type == "yarn" && closure.IsBerry(filepath.Join(src, p.Path)) {
			return true
		}
	}
	return false
}

// downloader is a client limited to the reviewed hosts, preceded by the read-only cache if one is given.
func downloader(hosts []string, cache string) network.Downloader {
	c := network.New(hosts)
	if cache == "" {
		return c
	}
	return network.WithCache{Downloader: c, Dir: cache}
}

// cmdPropose prints a supplement to review, on standard output (trust on first read of the registry).
func cmdPropose(args []string) int {
	o, err := readOptions(args)
	if err != nil || len(o.rest) != 2 {
		fmt.Fprintln(os.Stderr, "usage: closure propose <sources> '<packages>' [--cache dir]")
		return 64
	}
	packages, err := lockfiles.ReadPackages(o.rest[1])
	if err != nil {
		return refusals(err)
	}
	if o.hermetoProxies || o.hermetoConfig != "" {
		fmt.Fprintln(os.Stderr, "closure propose: --hermeto-proxies and --hermeto-config are for closure fetch only")
		return 64
	}
	p, err := closure.Propose(o.rest[0], packages, downloader(nil, o.cache))
	if err != nil {
		return refusals(err)
	}
	output := value.NewObject()
	for _, k := range p.Keys {
		h := value.NewObject()
		for _, x := range p.Value[k] {
			h.Set(x.Alg, x.Hex)
		}
		output.Add(k, h)
	}
	os.Stdout.Write(jsonstrict.Marshal(output, jsonstrict.Options{Indent: 1, SortKeys: true}))
	fmt.Println()
	fmt.Fprintf(os.Stderr, "%d proposed, %d without registry\n", len(p.Keys), len(p.Refusal))
	for i, x := range p.Refusal {
		if i == 10 {
			break
		}
		fmt.Fprintln(os.Stderr, x.Purl, ":", x.Reason)
	}
	return 0
}

// cmdUnpack, at build time, serves bare repositories from the closure; writes the path of the git setting.
func cmdUnpack(args []string) int {
	if len(args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: closure unpack <output> <dir>")
		return 64
	}
	p, err := closure.Unpack(args[0], args[1])
	if err != nil {
		return refusals(err)
	}
	fmt.Println(p)
	return 0
}
