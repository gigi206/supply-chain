package main

import (
	"errors"
	"fmt"
	"os"

	"closure/internal/common"
	"closure/internal/format/jsonstrict"
	"closure/internal/lockfiles"
	"closure/internal/value"
)

// cmdRead reads the lockfiles only, without network; writes for each package its entries (oracle form) and its
// edges, or its refusal. Used by the differential bench against the lockfile readers table of fermer.py.
func cmdRead(args []string) int {
	if len(args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: closure read <sources> '<[{\"type\": …, \"path\": …}]>'")
		return 64
	}
	packages, err := lockfiles.ReadPackages(args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, "REFUSED:", err)
		return 1
	}
	output := []any{}
	for _, p := range packages {
		o := value.NewObject()
		o.Add("type", p.Type)
		o.Add("path", p.Path)
		l, err := lockfiles.Readers[p.Type](args[0], p.Path, p.Options)
		if err != nil {
			var r *common.Refusal
			if !errors.As(err, &r) {
				o.Add("kind", "unreadable")
			} else {
				o.Add("kind", "refusal")
			}
			o.Add("refusal", err.Error())
		} else {
			es := []any{}
			for _, e := range l.Entries {
				es = append(es, lockfiles.EntryJSON(e))
			}
			o.Add("entries", es)
			as := []any{}
			for _, a := range l.Edges {
				as = append(as, []any{nodeText(a.From), nodeText(a.To), a.Scope})
			}
			o.Add("edges", as)
		}
		output = append(output, o)
	}
	os.Stdout.Write(jsonstrict.Marshal(output, jsonstrict.Options{Indent: 1}))
	fmt.Println()
	return 0
}

func nodeText(n lockfiles.Node) string {
	if n.Root {
		return "root"
	}
	return n.Type + ":" + n.Name + "@" + n.Version
}
