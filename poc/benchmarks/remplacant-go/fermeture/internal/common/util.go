package common

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"unicode/utf8"

	"closure/internal/format/jsonstrict"
	"closure/internal/pyrepr"
	"closure/internal/value"
)

// Hexadecimal sizes of the allowed algorithms.
var Sizes = map[string]int{"md5": 32, "sha1": 40, "sha224": 56, "sha256": 64, "sha384": 96, "sha512": 128,
	"sha3_224": 56, "sha3_256": 64, "sha3_384": 96, "sha3_512": 128}

var reHex = regexp.MustCompile(`^[0-9a-f]+$`)

// NormAlg mirrors the oracle hex-algorithm normalisation (verrous/commun.py): lowercase, "sha3-" becomes "sha3_", "sha-" without hyphen.
func NormAlg(alg string) string {
	a := strings.ToLower(alg)
	a = strings.ReplaceAll(a, "sha3-", "sha3_")
	return strings.ReplaceAll(a, "sha-", "sha")
}

// HexDigest checks a hexadecimal digest; returns {alg: h}.
func HexDigest(alg, h string) (Digests, error) {
	a := NormAlg(alg)
	n, ok := Sizes[a]
	if !ok || !reHex.MatchString(h) || len(h) != n {
		return nil, Refuse("unreadable digest: %s:%s", a, pyrepr.Str(h))
	}
	return Digests{{a, h}}, nil
}

var reSRI = regexp.MustCompile(`^(sha1|sha256|sha384|sha512)-([A-Za-z0-9+/]+={0,2})$`)

// SRI reads an SRI string (one or several digests).
func SRI(v string) (Digests, error) {
	var r Digests
	for _, x := range strings.Fields(v) {
		m := reSRI.FindStringSubmatch(x)
		if m == nil {
			return nil, Refuse("unreadable SRI digest: %s", pyrepr.Str(v))
		}
		b, err := b64Strict(m[2])
		if err != nil {
			return nil, Refuse("unreadable SRI digest: %s", pyrepr.Str(v))
		}
		d, err := HexDigest(m[1], hex.EncodeToString(b))
		if err != nil {
			return nil, err
		}
		if old, ok := r.Get(d[0].Alg); ok && old != d[0].Hex {
			return nil, Refuse("two different %s digests: %s", m[1], pyrepr.Str(v))
		}
		r = r.Set(d[0].Alg, d[0].Hex)
	}
	return r, nil
}

// b64Strict follows base64.b64decode(validate=True): padding required according to the length, no line break (Go's decoder skips
// them).
func b64Strict(s string) ([]byte, error) {
	if len(s)%4 != 0 {
		return nil, errors.New("length")
	}
	if strings.ContainsAny(s, "\r\n") {
		return nil, errors.New("line break")
	}
	return base64.StdEncoding.Strict().DecodeString(s)
}

// B64Strict is exported for NuGet (contentHash).
func B64Strict(s string) ([]byte, error) { return b64Strict(s) }

// Text reads a file as strict UTF-8.
func Text(f string) (string, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return "", Refuse("missing file: %s", filepath.Base(f))
		}
		if pe, ok := err.(*os.PathError); ok && strings.Contains(pe.Err.Error(), "is a directory") {
			return "", Refuse("missing file: %s", filepath.Base(f))
		}
		return "", Refuse("%s: %v", filepath.Base(f), err)
	}
	if !utf8.Valid(b) {
		return "", Refuse("file not UTF-8: %s", filepath.Base(f))
	}
	return string(b), nil
}

// ReadJSON reads strict JSON (duplicate keys refused).
func ReadJSON(t string) (any, error) {
	v, err := jsonstrict.Unmarshal([]byte(t))
	if err != nil {
		var d jsonstrict.ErrDuplicate
		if errors.As(err, &d) {
			return nil, &Refusal{Reason: err.Error()}
		}
		return nil, &Refusal{Reason: err.Error()}
	}
	return v, nil
}

// IsDict requires an object.
func IsDict(x any, what string) (*value.Object, error) {
	o, ok := x.(*value.Object)
	if !ok {
		return nil, Refuse("%s: dictionary expected", what)
	}
	return o, nil
}

// DictOrEmpty: (x or {}) then IsDict.
func DictOrEmpty(x any, what string) (*value.Object, error) {
	if !value.Truthy(x) {
		return value.NewObject(), nil
	}
	return IsDict(x, what)
}

// Resolve follows Path.resolve() (non-strict os.path.realpath of Python 3.13, copied step by step): links are
// followed component by component, even broken ones; a missing component is kept as is, and ".." goes up the path
// already resolved.
func Resolve(name string) string {
	rest := strings.Split(name, "/")
	for i, j := 0, len(rest)-1; i < j; i, j = i+1, j-1 {
		rest[i], rest[j] = rest[j], rest[i]
	}
	type part struct {
		name string
		mark bool // the target of a link has just been resolved: the next part is the link's path
	}
	stack := make([]part, len(rest))
	for i, x := range rest {
		stack[i] = part{name: x}
	}
	count := len(stack)
	pathname := "/"
	if !strings.HasPrefix(name, "/") {
		pathname, _ = os.Getwd()
	}
	seen := map[string]*string{}
	for count > 0 {
		x := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		if x.mark {
			link := stack[len(stack)-1]
			stack = stack[:len(stack)-1]
			c := pathname
			seen[link.name] = &c
			continue
		}
		count--
		if x.name == "" || x.name == "." {
			continue
		}
		if x.name == ".." {
			pathname = pathname[:strings.LastIndex(pathname, "/")]
			if pathname == "" {
				pathname = "/"
			}
			continue
		}
		fresh := pathname + "/" + x.name
		if pathname == "/" {
			fresh = "/" + x.name
		}
		st, err := os.Lstat(fresh)
		if err != nil {
			pathname = fresh
			continue
		}
		if st.Mode()&os.ModeSymlink == 0 {
			pathname = fresh
			continue
		}
		if v, ok := seen[fresh]; ok {
			if v != nil {
				pathname = *v
				continue
			}
			pathname = fresh // link loop
			continue
		}
		target, err := os.Readlink(fresh)
		if err != nil {
			pathname = fresh
			continue
		}
		if strings.HasPrefix(target, "/") {
			pathname = "/"
		}
		seen[fresh] = nil
		stack = append(stack, part{name: fresh}, part{mark: true})
		parts := strings.Split(target, "/")
		for i := len(parts) - 1; i >= 0; i-- {
			stack = append(stack, part{name: parts[i]})
		}
		count += len(parts)
	}
	return pathname
}

// Join follows "Path(root) / path": an absolute path replaces the root; ".." is not reduced.
func Join(root, pathname string) string {
	if strings.HasPrefix(pathname, "/") {
		return pathname
	}
	return strings.TrimRight(root, "/") + "/" + pathname
}

// Within returns root/path resolved; refuses an absolute path, a climb out, or a link that escapes.
func Within(root, pathname string) (string, error) {
	r := Resolve(root)
	p := Resolve(Join(r, pathname))
	if p != r && !strings.HasPrefix(p, r+"/") && r != "/" {
		return "", Refuse("path outside the sources: %s", pyrepr.Str(pathname))
	}
	return p, nil
}

// IsRegularFile tells whether p is a regular file (links followed).
func IsRegularFile(p string) bool {
	i, err := os.Stat(p)
	return err == nil && i.Mode().IsRegular()
}

// IsDirectory tells whether p is a directory (links followed).
func IsDirectory(p string) bool {
	i, err := os.Stat(p)
	return err == nil && i.IsDir()
}

// ArchiveName reads name and version of an npm archive (package/package.json), without extraction.
func ArchiveName(f string) (*string, *string, error) {
	b, err := os.ReadFile(f)
	if err != nil {
		return nil, nil, Refuse("unreadable archive: %s: %v", filepath.Base(f), err)
	}
	n, v, err := NpmName(b)
	if err != nil {
		var r *Refusal
		if errors.As(err, &r) && strings.HasPrefix(r.Reason, "package.json") {
			return nil, nil, err
		}
		return nil, nil, Refuse("unreadable archive: %s: %v", filepath.Base(f), err)
	}
	return n, v, nil
}

// NpmName reads name and version from the top-level package.json of an npm archive (.tgz).
func NpmName(b []byte) (*string, *string, error) {
	z, err := gzip.NewReader(bytes.NewReader(b))
	if err != nil {
		return nil, nil, err
	}
	t := tar.NewReader(z)
	for {
		h, err := t.Next()
		if err == io.EOF {
			return nil, nil, nil
		}
		if err != nil {
			return nil, nil, err
		}
		if h.Typeflag == tar.TypeReg && strings.Count(h.Name, "/") == 1 && strings.HasSuffix(h.Name, "/package.json") && h.Size < 1<<20 {
			c, err := io.ReadAll(t)
			if err != nil {
				return nil, nil, err
			}
			if !utf8.Valid(c) {
				return nil, nil, errors.New("package.json not UTF-8")
			}
			v, err := ReadJSON(string(c))
			if err != nil {
				return nil, nil, err
			}
			d, err := IsDict(v, "package.json")
			if err != nil {
				return nil, nil, err
			}
			n, _ := d.Get("name").(string)
			ver, _ := d.Get("version").(string)
			var pn, pv *string
			if d.Get("name") != nil {
				pn = &n
			}
			if d.Get("version") != nil {
				pv = &ver
			}
			return pn, pv, nil
		}
	}
}

var rePypi = regexp.MustCompile(`[-_.]+`)

// PypiName normalizes a Python name (PEP 503).
func PypiName(n string) string { return strings.ToLower(rePypi.ReplaceAllString(n, "-")) }

// Reached returns the nodes reached from depart in graphe.
func Reached[K comparable](graph map[K][]K, initial []K) map[K]bool {
	seen := map[K]bool{}
	stack := append([]K(nil), initial...)
	for len(stack) > 0 {
		n := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		if seen[n] {
			continue
		}
		seen[n] = true
		stack = append(stack, graph[n]...)
	}
	return seen
}
