// Package licenses reads the licenses declared in the archives already checked (part S): package.json (npm),
// Cargo.toml (crates), METADATA or PKG-INFO (Python), gem metadata, POM (Maven), nuspec (NuGet), rpm header, Debian
// machine-readable copyright (DEP-5) in the data of a .deb.
// A license is read as declared, never detected in the text: Go rarely declares one, and so has none.
package licenses

import (
	"archive/tar"
	"archive/zip"
	"bufio"
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"io"
	"net/textproto"
	"strings"

	"closure/internal/common"
	"closure/internal/debian"
	"closure/internal/format/tomlstrict"
	"closure/internal/format/xmltree"
	"closure/internal/value"
)

// Maximum size of a metadata file read.
const maxMeta = 4 << 20

// Declared returns the licenses declared by the file path (relative to deps/) with content b.
func Declared(pathname string, b []byte) []string {
	switch {
	case strings.HasSuffix(pathname, ".tgz") && (strings.HasPrefix(pathname, "npm/") || strings.HasPrefix(pathname, "npm-url/")):
		return npm(b)
	case strings.HasSuffix(pathname, ".zip") && strings.HasPrefix(pathname, "yarn/cache/"):
		return yarnZip(b)
	case strings.HasSuffix(pathname, ".crate"):
		return cargo(b)
	case strings.HasSuffix(pathname, ".whl"):
		return wheel(b)
	case strings.HasPrefix(pathname, "pip/") && (strings.HasSuffix(pathname, ".tar.gz") || strings.HasSuffix(pathname, ".zip")):
		return sdist(pathname, b)
	case strings.HasSuffix(pathname, ".gem"):
		return gem(b)
	case strings.HasSuffix(pathname, ".pom"):
		return pom(b)
	case strings.HasSuffix(pathname, ".nupkg"):
		return nupkg(b)
	case strings.HasSuffix(pathname, ".rpm"):
		return rpm(b)
	case strings.HasSuffix(pathname, ".deb"):
		l, _, _ := Deb(b)
		return l
	}
	return nil
}

// Deb returns the licenses of the machine-readable copyright file (DEP-5) of a .deb, the package name, and the
// target of /usr/share/doc/<package> when the package shares another package's copyright through a link.
func Deb(b []byte) (licenses []string, pkg, docLink string) {
	d, err := debian.ReadDeb(b)
	if err != nil {
		return nil, "", ""
	}
	if d.Copyright != nil {
		licenses, _ = debian.CopyrightLicenses(d.Copyright)
	}
	return licenses, d.Control.Get("Package"), d.DocLink
}

// tarMembers calls f for each regular file of a tar (gzip if gz).
func tarMembers(b []byte, gz bool, f func(name string, read func() []byte) bool) {
	var r io.Reader = bytes.NewReader(b)
	if gz {
		z, err := gzip.NewReader(r)
		if err != nil {
			return
		}
		r = z
	}
	t := tar.NewReader(r)
	for {
		h, err := t.Next()
		if err != nil {
			return
		}
		if h.Typeflag != tar.TypeReg || h.Size > maxMeta {
			continue
		}
		read := func() []byte { c, _ := io.ReadAll(t); return c }
		if f(h.Name, read) {
			return
		}
	}
}

// PackageJSON returns the licenses a package.json declares, with the rules of an npm archive (pnpm's store, closure/pnpm.go).
func PackageJSON(b []byte) []string { return owns(packageJSONLicenses(b)) }

func npm(b []byte) []string {
	var r []string
	tarMembers(b, true, func(name string, read func() []byte) bool {
		if strings.Count(name, "/") != 1 || !strings.HasSuffix(name, "/package.json") {
			return false
		}
		r = packageJSONLicenses(read())
		return true
	})
	return owns(r)
}

// yarnZip reads the package.json of the package itself in a zip of yarn 2+ (node_modules/<name>/package.json, the scope
// included), with the rules of an npm archive.
func yarnZip(b []byte) []string {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil
	}
	var r []string
	n := 0
	for _, f := range z.File {
		rest, ok := strings.CutPrefix(f.Name, "node_modules/")
		if !ok || !strings.HasSuffix(rest, "/package.json") || !f.Mode().IsRegular() {
			continue
		}
		parts := strings.Split(rest, "/")
		if !(len(parts) == 2 || (len(parts) == 3 && strings.HasPrefix(parts[0], "@"))) {
			continue
		}
		n++
		rc, err := f.Open()
		if err != nil {
			return nil
		}
		c, err := io.ReadAll(io.LimitReader(rc, 1<<24))
		rc.Close()
		if err != nil {
			return nil
		}
		r = packageJSONLicenses(c)
	}
	if n != 1 { // one package per zip, or nothing is read
		return nil
	}
	return owns(r)
}

// packageJSONLicenses: the license (or licenses) declared by a package.json.
func packageJSONLicenses(t []byte) []string {
	var r []string
	{
		v, err := common.ReadJSON(string(t))
		if err != nil {
			return nil
		}
		d, _ := v.(*value.Object)
		switch l := d.Get("license").(type) {
		case string:
			r = append(r, l)
		case *value.Object:
			if t, ok := l.Get("type").(string); ok {
				r = append(r, t)
			}
		}
		if ls, ok := d.Get("licenses").([]any); ok && len(r) == 0 {
			for _, x := range ls {
				if o, ok := x.(*value.Object); ok {
					if t, ok := o.Get("type").(string); ok {
						r = append(r, t)
					}
				} else if s, ok := x.(string); ok {
					r = append(r, s)
				}
			}
		}
	}
	return r
}

func cargo(b []byte) []string {
	var r []string
	tarMembers(b, true, func(name string, read func() []byte) bool {
		if strings.Count(name, "/") != 1 || !strings.HasSuffix(name, "/Cargo.toml") {
			return false
		}
		d, err := tomlstrict.Read(string(read()))
		if err != nil {
			return true
		}
		p, _ := d.Get("package").(*value.Object)
		if l, ok := p.Get("license").(string); ok {
			r = append(r, l)
		} else if f, ok := p.Get("license-file").(string); ok {
			r = append(r, "LicenseRef-file:"+f)
		}
		return true
	})
	return owns(r)
}

// pyMetadata reads License-Expression, otherwise License (first line), of a METADATA or PKG-INFO.
func pyMetadata(t []byte) []string {
	r := textproto.NewReader(bufio.NewReader(bytes.NewReader(t)))
	h, _ := r.ReadMIMEHeader()
	if e := h.Get("License-Expression"); e != "" {
		return []string{e}
	}
	if l := strings.TrimSpace(strings.SplitN(h.Get("License"), "\n", 2)[0]); l != "" && l != "UNKNOWN" && len(l) < 200 {
		return []string{l}
	}
	var r2 []string
	for _, c := range h.Values("Classifier") {
		if strings.HasPrefix(c, "License :: ") {
			p := strings.Split(c, " :: ")
			r2 = append(r2, p[len(p)-1])
		}
	}
	return r2
}

func wheel(b []byte) []string {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil
	}
	for _, f := range z.File {
		if strings.Count(f.Name, "/") == 1 && strings.HasSuffix(f.Name, ".dist-info/METADATA") && f.UncompressedSize64 < maxMeta {
			rc, err := f.Open()
			if err != nil {
				return nil
			}
			c, _ := io.ReadAll(rc)
			rc.Close()
			return owns(pyMetadata(c))
		}
	}
	return nil
}

func sdist(pathname string, b []byte) []string {
	var r []string
	if strings.HasSuffix(pathname, ".zip") {
		z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
		if err != nil {
			return nil
		}
		for _, f := range z.File {
			if strings.Count(f.Name, "/") == 1 && strings.HasSuffix(f.Name, "/PKG-INFO") {
				rc, err := f.Open()
				if err != nil {
					return nil
				}
				c, _ := io.ReadAll(io.LimitReader(rc, maxMeta))
				rc.Close()
				return owns(pyMetadata(c))
			}
		}
		return nil
	}
	tarMembers(b, true, func(name string, read func() []byte) bool {
		if strings.Count(name, "/") == 1 && strings.HasSuffix(name, "/PKG-INFO") {
			r = pyMetadata(read())
			return true
		}
		return false
	})
	return owns(r)
}

// gem: metadata.gz is a Ruby YAML (!ruby/object tags); only the "licenses:" list is read, line
// by line, without evaluating the rest.
func gem(b []byte) []string {
	var r []string
	tarMembers(b, false, func(name string, read func() []byte) bool {
		if name != "metadata.gz" {
			return false
		}
		z, err := gzip.NewReader(bytes.NewReader(read()))
		if err != nil {
			return true
		}
		t, _ := io.ReadAll(io.LimitReader(z, maxMeta))
		inside := false
		for _, l := range strings.Split(string(t), "\n") {
			switch {
			case strings.HasPrefix(l, "licenses:"):
				rest := strings.TrimSpace(strings.TrimPrefix(l, "licenses:"))
				if strings.HasPrefix(rest, "[") {
					for _, x := range strings.Split(strings.Trim(rest, "[]"), ",") {
						if x = strings.Trim(strings.TrimSpace(x), `"'`); x != "" {
							r = append(r, x)
						}
					}
					return true
				}
				inside = true
			case inside && strings.HasPrefix(l, "- "):
				r = append(r, strings.Trim(strings.TrimSpace(l[2:]), `"'`))
			case inside:
				return true
			}
		}
		return true
	})
	return owns(r)
}

func pom(b []byte) []string {
	if bytes.Contains(b, []byte("<!DOCTYPE")) || bytes.Contains(b, []byte("<!ENTITY")) {
		return nil
	}
	x, err := xmltree.Read(b)
	if err != nil {
		return nil
	}
	var r []string
	for _, ls := range x.Children {
		if ls.Name != "licenses" {
			continue
		}
		for _, l := range ls.Children {
			for _, n := range l.Children {
				if n.Name == "name" && strings.TrimSpace(n.Text) != "" {
					r = append(r, strings.TrimSpace(n.Text))
				}
			}
		}
	}
	return owns(r)
}

func nupkg(b []byte) []string {
	z, err := zip.NewReader(bytes.NewReader(b), int64(len(b)))
	if err != nil {
		return nil
	}
	for _, f := range z.File {
		if strings.Contains(f.Name, "/") || !strings.HasSuffix(strings.ToLower(f.Name), ".nuspec") || f.UncompressedSize64 > maxMeta {
			continue
		}
		rc, err := f.Open()
		if err != nil {
			return nil
		}
		c, _ := io.ReadAll(rc)
		rc.Close()
		if bytes.Contains(c, []byte("<!DOCTYPE")) {
			return nil
		}
		x, err := xmltree.Read(c)
		if err != nil {
			return nil
		}
		for _, m := range x.Children {
			if m.Name != "metadata" {
				continue
			}
			for _, l := range m.Children {
				if l.Name == "license" {
					if t, _ := l.Attr("type"); t == "expression" {
						return owns([]string{strings.TrimSpace(l.Text)})
					}
					return owns([]string{"LicenseRef-file:" + strings.TrimSpace(l.Text)})
				}
			}
			for _, l := range m.Children {
				if l.Name == "licenseUrl" && strings.TrimSpace(l.Text) != "" {
					return []string{"LicenseRef-url:" + strings.TrimSpace(l.Text)}
				}
			}
		}
	}
	return nil
}

// rpm: LICENSE tag (1014) of the main header, after the lead (96 bytes) and the signature header.
func rpm(b []byte) []string {
	if len(b) < 96 || !bytes.Equal(b[:4], []byte{0xed, 0xab, 0xee, 0xdb}) {
		return nil
	}
	readHeader := func(off int) (map[uint32][]byte, int, bool) {
		if off+16 > len(b) || !bytes.Equal(b[off:off+3], []byte{0x8e, 0xad, 0xe8}) {
			return nil, 0, false
		}
		n, size := int(binary.BigEndian.Uint32(b[off+8:])), int(binary.BigEndian.Uint32(b[off+12:]))
		start := off + 16 + 16*n
		if n > 100000 || start+size > len(b) {
			return nil, 0, false
		}
		r := map[uint32][]byte{}
		for i := 0; i < n; i++ {
			e := b[off+16+16*i:]
			tag, kind, o := binary.BigEndian.Uint32(e), binary.BigEndian.Uint32(e[4:]), int(binary.BigEndian.Uint32(e[8:]))
			if kind == 6 && o < size {
				s := b[start+o : start+size]
				if z := bytes.IndexByte(s, 0); z >= 0 {
					r[tag] = s[:z]
				}
			}
		}
		return r, start + size, true
	}
	_, end, ok := readHeader(96)
	if !ok {
		return nil
	}
	if r := end % 8; r != 0 {
		end += 8 - r
	}
	h, _, ok := readHeader(end)
	if !ok {
		return nil
	}
	if l, ok := h[1014]; ok && len(l) > 0 {
		return []string{string(l)}
	}
	return nil
}

func owns(l []string) []string {
	var r []string
	for _, x := range l {
		x = strings.TrimSpace(x)
		if x != "" && !common.A(r, x) {
			r = append(r, x)
		}
	}
	return r
}
