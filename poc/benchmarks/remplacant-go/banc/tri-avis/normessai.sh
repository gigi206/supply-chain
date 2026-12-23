#!/usr/bin/env bash
# Boucle de norm (GO-2026-5970) : code de src/vendor de Go 1.27.5 copié dans un module jetable. Témoin : Iter ; mesure : ce qu'appelle idna.
set -euo pipefail
R=$HOME/.cache/supply-chain-argo-l3/remplacant-go/tri-avis; G=$R/racine/usr/local/go; D=$R/norm; rm -r -f -- "${D:?}"; mkdir -p "$D/x"
cp -r "$G/src/vendor/golang.org/x/text" "$D/x/text"; mkdir -p "$D/x/net"; cp -r "$G/src/vendor/golang.org/x/net/idna" "$D/x/net/idna"; chmod -R u+w "$D"
grep -rl 'golang.org/x/' "$D/x" | xargs sed -i 's#"golang.org/x/#"essai/x/#'
cat > "$D/go.mod" <<'M'
module essai
go 1.27
M
cat > "$D/main.go" <<'M'
package main

import (
	"fmt"
	"math/rand"
	"net/http"
	"net/url"
	"os"
	"sync/atomic"
	"time"

	"essai/x/net/idna"
	"essai/x/text/unicode/norm"
)

var pan atomic.Bool

var morceaux = []string{"\xf3\xcc\x80", "\xf3\xcc", "\xcc\x80", "\xf3", "\xe2\xcc\x81", "\xff", "\x80", "\xc3", "\xe2\x82", "\xf0\x9f\x98", "e", "\u0301", "\u0345", "\u1100", "\u1161", "\uac00", "é", "a", ".", "\u0300", "ß", "\u200d", "\U0001D15F"}

func chaine(r *rand.Rand) string {
	s := ""
	for n := 1 + r.Intn(40); n > 0; n-- {
		s += morceaux[r.Intn(len(morceaux))]
	}
	return s
}

// borne : f rend-elle la main en 3 s ?
func borne(f func()) bool {
	c := make(chan bool, 1)
	go func() {
		defer func() {
			if e := recover(); e != nil {
				fmt.Println("PANIQUE", e)
			}
		}()
		f()
		c <- true
	}()
	select {
	case <-c:
		return true
	case <-time.After(3 * time.Second):
		return false
	}
}

func main() {
	r := rand.New(rand.NewSource(1))
	// témoin : Iter ne progresse plus (compte borné, aucune vraie boucle infinie)
	bloques, ex, paniques, exp := 0, "", 0, ""
	for n := 0; n < 300000; n++ {
		s := chaine(r)
		var i norm.Iter
		i.InitString([]norm.Form{norm.NFC, norm.NFD, norm.NFKC, norm.NFKD}[n%4], s)
		t, panique := 0, false
		func() {
			defer func() { panique = recover() != nil }()
			for !i.Done() && t < 100*len(s)+100 {
				i.Next()
				t++
			}
		}()
		if panique {
			paniques++
			if exp == "" {
				exp = fmt.Sprintf("%q", s)
			}
		} else if !i.Done() {
			bloques++
			if ex == "" {
				ex = fmt.Sprintf("%q", s)
			}
		}
	}
	fmt.Printf("témoin Iter : %d blocage(s) et %d panique(s) sur 300000 ; exemples %.60s et %.60s\n", bloques, paniques, ex, exp)
	// mesure : les fonctions appelées par idna, puis idna, puis net/http de Go 1.27.5 lui-même
	fin, n, der := time.Now().Add(20*time.Second), 0, ""
	ok := borne(func() {}) && func() bool {
		for time.Now().Before(fin) {
			lot := make([]string, 2000)
			for k := range lot {
				lot[k] = chaine(r)
			}
			if !borne(func() {
				for _, s := range lot {
					der = s
					pan.Store(true)
					norm.NFC.String(s)
					norm.NFC.IsNormalString(s)
					norm.NFC.Bytes([]byte(s))
					norm.NFC.QuickSpan([]byte(s))
					idna.Lookup.ToASCII(s)
					idna.Punycode.ToASCII(s)
					req := &http.Request{Method: "GET", URL: &url.URL{Scheme: "http", Host: s, Path: "/"}, Header: http.Header{}}
					req.Write(rien{})
					pan.Store(false)
				}
			}) {
				return false
			}
			n += len(lot)
		}
		return true
	}()
	fmt.Printf("idna et net/http : %d chaînes, sans blocage : %v", n, ok)
	if !ok {
		fmt.Printf(", dernière %q", der)
	}
	fmt.Println()
	os.Exit(0)
}

type rien struct{}

func (rien) Write(b []byte) (int, error) { return len(b), nil }
M
cd "$D"; env GOROOT="$G" GOTOOLCHAIN=local GOPROXY=off GOFLAGS=-mod=mod GOCACHE="$D/cache" CGO_ENABLED=0 GOMAXPROCS=2 GOMEMLIMIT=2GiB "$G/bin/go" build -o essai . && "$G/bin/go" version -m essai | head -1 && timeout 60 ./essai
