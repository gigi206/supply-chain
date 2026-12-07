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
	"closure/internal/value"
)

// options extracts --supplement f, --settings f, --wheels and --cache d from an argument list.
type options struct {
	supplement, settings, cache string
	wheels                      bool
	rest                        []string
}

func readOptions(args []string) (options, error) {
	var o options
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--wheels":
			o.wheels = true
		case "--supplement", "--settings", "--cache":
			if i+1 >= len(args) {
				return o, fmt.Errorf("%s without a file", args[i])
			}
			switch args[i] {
			case "--supplement":
				o.supplement = args[i+1]
			case "--settings":
				o.settings = args[i+1]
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
		fmt.Fprintln(os.Stderr, "usage: closure fetch <sources> <output> '<packages>' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir]")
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
	opts.Net = downloader(opts.Settings.Hosts, o.cache)
	opts.Log = func(s string) { fmt.Fprintln(os.Stderr, s) }
	if o.cache != "" && hasGomod(packages) {
		opts.Log("gomod: the cache is not read for gomod, the real go downloads (owner's decision of 07/12/2026)")
	}
	// yarn 2+: yarn downloads from its default registry; closure's own client fetches the archives of the conditional entries,
	// without the read-only cache (owner's decisions of 07/12/2026, cadrage-yarn-registre.md)
	opts.YarnNet = downloader(opts.Settings.Hosts, "")
	if o.cache != "" && hasBerry(src, packages) {
		opts.Log("yarn 2+: the cache is not read for yarn 2+, the real yarn downloads (owner's decision of 07/12/2026)")
	}
	// package-locks: npm downloads from https://registry.npmjs.org/ (no proxy in closure fetch yet: chapter « mandataires »)
	for _, p := range packages {
		if p.Type == "npm" && o.cache != "" {
			opts.Log("npm: the cache is not read for package-locks, the real npm downloads (owner's decision of 07/12/2026)")
			break
		}
	}
	r, err := closure.Fetch(src, output, packages, opts)
	if err != nil {
		return refusals(err)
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
