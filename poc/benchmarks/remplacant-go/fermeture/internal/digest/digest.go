// Package empreinte computes and verifies the digests of received files: hash algorithms, Go "h1" dirhash,
// NuGet package without its repository signature. Port of the functions of the same role in fermer.py.
package digest

import (
	"archive/zip"
	"bytes"
	"crypto/md5"
	"crypto/sha1"
	"crypto/sha256"
	"crypto/sha3"
	"crypto/sha512"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"hash"
	"io"
	"sort"
	"strings"

	"closure/internal/common"
)

// Strong: a file is accepted only if at least one of these digests is verified.
var Strong = map[string]bool{"sha224": true, "sha256": true, "sha384": true, "sha512": true, "sha3_224": true, "sha3_256": true,
	"sha3_384": true, "sha3_512": true, "h1": true}

// New returns the hash of the algorithm (hashlib names).
func New(alg string) (hash.Hash, error) {
	switch alg {
	case "md5":
		return md5.New(), nil
	case "sha1":
		return sha1.New(), nil
	case "sha224":
		return sha256.New224(), nil
	case "sha256":
		return sha256.New(), nil
	case "sha384":
		return sha512.New384(), nil
	case "sha512":
		return sha512.New(), nil
	case "sha3_224":
		return sha3.New224(), nil
	case "sha3_256":
		return sha3.New256(), nil
	case "sha3_384":
		return sha3.New384(), nil
	case "sha3_512":
		return sha3.New512(), nil
	}
	return nil, common.Refuse("unexpected algorithm: %s", alg)
}

// Hex returns the hexadecimal digest of b.
func Hex(alg string, b []byte) (string, error) {
	h, err := New(alg)
	if err != nil {
		return "", err
	}
	h.Write(b)
	return hex.EncodeToString(h.Sum(nil)), nil
}

// SHA256 returns the hexadecimal sha256 of b.
func SHA256(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

// H1Zip mirrors the oracle zip dirhash (fermer.py): "h1" dirhash of a Go module archive.
func H1Zip(b []byte) (string, error) {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return "", common.Refuse("File is not a zip file")
	}
	var names []string
	seen := map[string]*zip.File{}
	for _, f := range z.File {
		if strings.HasSuffix(f.Name, "/") {
			continue
		}
		if _, ok := seen[f.Name]; ok {
			return "", common.Refuse("Go archive with duplicate names")
		}
		seen[f.Name] = f
		names = append(names, f.Name)
	}
	sort.Strings(names)
	s := sha256.New()
	for _, n := range names {
		r, err := seen[n].Open()
		if err != nil {
			return "", common.Refuse("unreadable Go archive: %v", err)
		}
		c, err := io.ReadAll(r)
		r.Close()
		if err != nil {
			return "", common.Refuse("unreadable Go archive: %v", err)
		}
		fmt.Fprintf(s, "%s  %s\n", SHA256(c), n)
	}
	return base64.StdEncoding.EncodeToString(s.Sum(nil)), nil
}

// H1Mod mirrors the oracle go.mod dirhash (fermer.py): dirhash of a go.mod alone.
func H1Mod(b []byte) string {
	s := sha256.Sum256([]byte(SHA256(b) + "  go.mod\n"))
	return base64.StdEncoding.EncodeToString(s[:])
}

// Verify mirrors the oracle verification step (fermer.py): all digests given must be correct, at least one strong. Returns the verified
// names, in the order of the digests.
func Verify(b []byte, hs common.Digests) ([]string, error) {
	var ok []string
	strong := false
	for _, x := range hs {
		var calc string
		var err error
		if x.Alg == "h1" {
			calc, err = H1Zip(b)
		} else {
			calc, err = Hex(x.Alg, b)
		}
		if err != nil {
			return nil, err
		}
		if calc != x.Hex {
			return nil, common.Refuse("%s digest mismatch: expected %s…, got %s…", x.Alg, prefix(x.Hex, 24), prefix(calc, 24))
		}
		ok = append(ok, x.Alg)
		strong = strong || Strong[x.Alg]
	}
	if !strong {
		l := "none"
		if len(ok) > 0 {
			l = "['" + strings.Join(ok, "', '") + "']"
		}
		return nil, common.Refuse("no strong digest verified (%s)", l)
	}
	return ok, nil
}

func prefix(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n]
}

// VerifyAmong mirrors the oracle verify-among step for Gradle (fermer.py): for each algorithm, the computed value must be one of the allowed ones.
func VerifyAmong(b []byte, values map[string][]string) (map[string]string, error) {
	algs := make([]string, 0, len(values))
	for a := range values {
		algs = append(algs, a)
	}
	sort.Strings(algs)
	ok := map[string]string{}
	strong := false
	for _, a := range algs {
		calc, err := Hex(a, b)
		if err != nil {
			return nil, err
		}
		if !common.A(values[a], calc) {
			return nil, common.Refuse("%s digest mismatch: got %s…, none of the %d allowed", a, prefix(calc, 24), len(values[a]))
		}
		ok[a] = calc
		strong = strong || Strong[a]
	}
	if !strong {
		return nil, common.Refuse("no strong digest verified")
	}
	return ok, nil
}

// NugetUnsigned mirrors the oracle unsigned-nupkg step (fermer.py): the .nupkg without its .signature.p7s entry (the last one), headers
// realigned; this is what contentHash measures. Without signature: unchanged.
func NugetUnsigned(b []byte) ([]byte, error) {
	e := bytes.LastIndex(b, []byte("PK\x05\x06"))
	if e < 0 || len(b)-e < 22 {
		return nil, common.Refuse("nupkg: end of central directory missing")
	}
	le := binary.LittleEndian
	disk, cdDisk, nHere, n := le.Uint16(b[e+4:]), le.Uint16(b[e+6:]), le.Uint16(b[e+8:]), le.Uint16(b[e+10:])
	cdSize, cdStart, lcom := le.Uint32(b[e+12:]), le.Uint32(b[e+16:]), le.Uint16(b[e+20:])
	if n == 0xFFFF || cdStart == 0xFFFFFFFF || disk != 0 || cdDisk != 0 || nHere != n || int(cdStart)+int(cdSize) != e {
		return nil, common.Refuse("nupkg: unexpected form (zip64, multi-disk or offset directory)")
	}
	type rec struct {
		i, l int
		name string
		off  int
	}
	var recs []rec
	i := int(cdStart)
	for k := 0; k < int(n); k++ {
		if i+46 > len(b) || string(b[i:i+4]) != "PK\x01\x02" {
			return nil, common.Refuse("nupkg: unreadable central directory")
		}
		ln, lx, lc := int(le.Uint16(b[i+28:])), int(le.Uint16(b[i+30:])), int(le.Uint16(b[i+32:]))
		if i+46+ln > len(b) {
			return nil, common.Refuse("nupkg: truncated zip")
		}
		recs = append(recs, rec{i, 46 + ln + lx + lc, string(b[i+46 : i+46+ln]), int(le.Uint32(b[i+42:]))})
		i += 46 + ln + lx + lc
	}
	var sig []rec
	for _, r := range recs {
		if r.name == ".signature.p7s" {
			sig = append(sig, r)
		}
	}
	if len(sig) == 0 {
		return b, nil
	}
	if len(sig) > 1 {
		return nil, common.Refuse("nupkg: two signatures")
	}
	lr, off := sig[0].l, sig[0].off
	if off+30 > len(b) || string(b[off:off+4]) != "PK\x03\x04" {
		return nil, common.Refuse("nupkg: unreadable local header of the signature")
	}
	sizeC := int(le.Uint32(b[off+18:]))
	ln, lx := int(le.Uint16(b[off+26:])), int(le.Uint16(b[off+28:]))
	if off+30+ln+lx+sizeC != int(cdStart) {
		return nil, common.Refuse("nupkg: the signature is not the last entry")
	}
	lg := int(cdStart) - off
	r := append([]byte(nil), b[:off]...)
	for _, x := range recs {
		if x.name == ".signature.p7s" {
			continue
		}
		if x.off > off {
			return nil, common.Refuse("nupkg: entry after the signature")
		}
		r = append(r, b[x.i:x.i+x.l]...)
	}
	end := make([]byte, 22)
	le.PutUint32(end[0:], 0x06054b50)
	le.PutUint16(end[8:], n-1)
	le.PutUint16(end[10:], n-1)
	le.PutUint32(end[12:], cdSize-uint32(lr))
	le.PutUint32(end[16:], cdStart-uint32(lg))
	le.PutUint16(end[20:], lcom)
	r = append(r, end...)
	return append(r, b[e+22:]...), nil
}
