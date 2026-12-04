// Probe of the yamlstrict differential bench: reads a JSON list of texts (file given as argument) and writes, for each,
// {"ok": value} or {"refusal": reason}, in order, as JSON on standard output.
package main

import (
	"encoding/json"
	"fmt"
	"os"

	"closure/internal/format/jsonstrict"
	"closure/internal/format/yamlstrict"
	"closure/internal/value"
)

func main() {
	b, err := os.ReadFile(os.Args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	var texts []string
	if err := json.Unmarshal(b, &texts); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	r := make([]any, 0, len(texts))
	for _, t := range texts {
		o := value.NewObject()
		v, err := yamlstrict.Read(t)
		if err != nil {
			if _, ok := err.(*yamlstrict.Unreadable); !ok {
				o.Add("other", err.Error())
			} else {
				o.Add("refusal", err.Error())
			}
		} else {
			o.Add("ok", v)
		}
		r = append(r, o)
	}
	os.Stdout.Write(jsonstrict.Marshal(r, jsonstrict.Options{}))
}
