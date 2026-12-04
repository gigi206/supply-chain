// Command closure is the replacement for Hermeto. It fetches a project's dependencies offline according to its lockfiles,
// checks each file against the lockfile, writes the SBOMs (CycloneDX 1.6, SPDX 2.3) with edges, scope and declared
// licenses, and prepares the offline build environment.
//
// Subcommands:
//
//	closure fetch <sources> <output> '<packages>' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir]
//	closure propose <sources> '<packages>' [--cache dir]
//	closure unpack <output> <dir>
//	closure env <output> <work-dir> [--format sh|json]
//	closure inject <output> <sources> '<packages>'
//	closure read <sources> '<packages>'
//	closure hermeto ...  (or the binary named hermeto): Hermeto's command line, for Konflux (internal/hermeto)
package main

import (
	"fmt"
	"os"
	"path/filepath"

	"closure/internal/hermeto"
)

func main() {
	// called as "hermeto" (Konflux's prefetch-dependencies task), or "closure hermeto ...": Hermeto's command line
	if filepath.Base(os.Args[0]) == "hermeto" {
		os.Exit(hermeto.Main(os.Args[1:]))
	}
	if len(os.Args) > 1 && os.Args[1] == "hermeto" {
		os.Exit(hermeto.Main(os.Args[2:]))
	}
	if len(os.Args) < 2 {
		usage()
		os.Exit(64)
	}
	commands := map[string]func([]string) int{
		"read":    cmdRead,
		"fetch":   cmdFetch,
		"propose": cmdPropose,
		"unpack":  cmdUnpack,
		"env":     cmdEnv,
		"inject":  cmdInject,
	}
	c, ok := commands[os.Args[1]]
	if !ok {
		usage()
		os.Exit(64)
	}
	os.Exit(c(os.Args[2:]))
}

func usage() {
	fmt.Fprintln(os.Stderr, `usage:
  closure fetch <sources> <output> '<packages>' [--supplement f.json] [--settings f.json] [--wheels] [--cache dir]
  closure propose <sources> '<packages>' [--cache dir]
  closure unpack <output> <dir>
  closure env <output> <work-dir> [--format sh|json]
  closure inject <output> <sources> '<packages>'
  closure read <sources> '<packages>'`)
}
