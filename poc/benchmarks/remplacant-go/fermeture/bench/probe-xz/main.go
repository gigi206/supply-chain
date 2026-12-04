// Command probe-xz decodes each .xz file given as argument with the module's decoder and prints "<sha256> <file>",
// or "ERROR <message> <file>". Bench only: compared with xz -dc by the bench script.
package main

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"os"

	"closure/internal/xz"
)

func main() {
	for _, f := range os.Args[1:] {
		fmt.Println(one(f) + " " + f)
	}
}

func one(f string) string {
	r, err := os.Open(f)
	if err != nil {
		return "ERROR " + err.Error()
	}
	defer r.Close()
	x, err := xz.NewReader(r)
	if err != nil {
		return "ERROR " + err.Error()
	}
	h := sha256.New()
	if _, err := io.Copy(h, x); err != nil {
		return fmt.Sprintf("ERROR %v", err)
	}
	return hex.EncodeToString(h.Sum(nil))
}
