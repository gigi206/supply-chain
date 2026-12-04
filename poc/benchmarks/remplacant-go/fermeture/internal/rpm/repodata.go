package rpm

import (
	"bytes"
	"compress/gzip"
	"crypto/sha256"
	"encoding/hex"
	"encoding/xml"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
)

// RepoPackage is one verified rpm of a repository: its header, file name, sha256 and size.
type RepoPackage struct {
	Package
	Href   string // file name relative to the location base
	SHA256 string
	Size   int64
}

func esc(s string) string {
	var b bytes.Buffer
	_ = xml.EscapeText(&b, []byte(s))
	return b.String()
}

// splitEVR splits [epoch:]version[-release] as createrepo_c's cr_str_to_evr: epoch "0" when absent, release "" when absent.
func splitEVR(s string) (epoch, ver, rel string) {
	epoch = "0"
	if e, rest, ok := strings.Cut(s, ":"); ok && e != "" && strings.Trim(e, "0123456789") == "" {
		epoch, s = e, rest
	}
	if i := strings.LastIndex(s, "-"); i >= 0 {
		return epoch, s[:i], s[i+1:]
	}
	return epoch, s, ""
}

func flagName(f uint32) string {
	switch f & (SenseLess | SenseGreater | SenseEqual) {
	case SenseLess:
		return "LT"
	case SenseGreater:
		return "GT"
	case SenseEqual:
		return "EQ"
	case SenseLess | SenseEqual:
		return "LE"
	case SenseGreater | SenseEqual:
		return "GE"
	}
	return ""
}

// libcFilter keeps, among the requires on libc.so.6, only the one of the highest GLIBC version, put last, as
// createrepo_c does (the others are implied by it).
func libcFilter(deps []Dep) []Dep {
	var best *Dep
	bestVer := ""
	var out []Dep
	for i, d := range deps {
		if !strings.HasPrefix(d.Name, "libc.so.6") {
			out = append(out, d)
			continue
		}
		v := ""
		if a := strings.Index(d.Name, "(GLIBC_"); a >= 0 {
			if b := strings.Index(d.Name[a:], ")"); b > 0 {
				v = d.Name[a+7 : a+b]
			}
		}
		if best == nil || Vercmp(v, bestVer) > 0 {
			best, bestVer = &deps[i], v
		}
	}
	if best != nil {
		out = append(out, *best)
	}
	return out
}

// selfRequire tells whether the package itself satisfies a require: an identical provide (name, sense, version), or
// one of its primary files; createrepo_c leaves those out of primary.
func selfRequire(p Package, d Dep) bool {
	key := func(x Dep) string { return x.Name + "\x00" + flagName(x.Flags) + "\x00" + x.EVR }
	for _, x := range p.Provides {
		if key(x) == key(d) {
			return true
		}
	}
	if strings.HasPrefix(d.Name, "/") && primaryFile(d.Name) {
		for _, f := range p.Files {
			if f.Path == d.Name {
				return true
			}
		}
	}
	return false
}

func depEntries(b *strings.Builder, tag string, deps []Dep, requires bool) {
	if requires {
		deps = libcFilter(deps)
	}
	seen := map[string]bool{}
	var out []string
	for _, d := range deps {
		if requires && strings.HasPrefix(d.Name, "rpmlib(") {
			continue // rpm's own capabilities, as createrepo_c
		}
		s := `<rpm:entry name="` + esc(d.Name) + `"`
		if fl := flagName(d.Flags); fl != "" && d.EVR != "" {
			e, v, r := splitEVR(d.EVR)
			s += ` flags="` + fl + `" epoch="` + esc(e) + `" ver="` + esc(v) + `"`
			if r != "" {
				s += ` rel="` + esc(r) + `"`
			}
		}
		if requires && d.Pre() {
			s += ` pre="1"`
		}
		s += "/>"
		if !seen[s] {
			seen[s] = true
			out = append(out, s)
		}
	}
	if len(out) == 0 {
		return
	}
	b.WriteString("    <rpm:" + tag + ">\n")
	for _, s := range out {
		b.WriteString("      " + s + "\n")
	}
	b.WriteString("    </rpm:" + tag + ">\n")
}

// primaryFile is createrepo_c's cr_is_primary: the files every client needs for file dependencies.
func primaryFile(p string) bool {
	return strings.HasPrefix(p, "/etc/") || p == "/usr/lib/sendmail" || strings.Contains(p, "bin/")
}

func fileLine(f File) string {
	t := ""
	switch {
	case f.Dir:
		t = ` type="dir"`
	case f.Ghost:
		t = ` type="ghost"`
	}
	return "<file" + t + ">" + esc(f.Path) + "</file>"
}

func version(p Package) string {
	return `<version epoch="` + esc(p.Epoch) + `" ver="` + esc(p.Version) + `" rel="` + esc(p.Release) + `"/>`
}

// documents builds primary.xml, filelists.xml and other.xml for the packages; base, when set, is the xml:base of
// every location (the directory holding the rpm files).
func documents(pkgs []RepoPackage, base string) (primary, filelists, other []byte) {
	n := strconv.Itoa(len(pkgs))
	var p, f, o strings.Builder
	p.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n" +
		`<metadata xmlns="http://linux.duke.edu/metadata/common" xmlns:rpm="http://linux.duke.edu/metadata/rpm" packages="` + n + `">` + "\n")
	f.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n" + `<filelists xmlns="http://linux.duke.edu/metadata/filelists" packages="` + n + `">` + "\n")
	o.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n" + `<otherdata xmlns="http://linux.duke.edu/metadata/other" packages="` + n + `">` + "\n")
	for _, x := range pkgs {
		loc := `<location href="` + esc(x.Href) + `"/>`
		if base != "" {
			loc = `<location xml:base="` + esc(base) + `" href="` + esc(x.Href) + `"/>`
		}
		p.WriteString(`<package type="rpm">` + "\n" +
			"  <name>" + esc(x.Name) + "</name>\n  <arch>" + esc(x.Arch) + "</arch>\n  " + version(x.Package) + "\n" +
			`  <checksum type="sha256" pkgid="YES">` + x.SHA256 + "</checksum>\n" +
			"  <summary>" + esc(x.Summary) + "</summary>\n  <description>" + esc(x.Description) + "</description>\n" +
			"  <packager>" + esc(x.Packager) + "</packager>\n  <url>" + esc(x.URL) + "</url>\n" +
			fmt.Sprintf(`  <time file="%d" build="%d"/>`, x.BuildTime, x.BuildTime) + "\n" +
			fmt.Sprintf(`  <size package="%d" installed="%d" archive="%d"/>`, x.Size, x.InstalledSize, x.ArchiveSize) + "\n" +
			"  " + loc + "\n  <format>\n" +
			"    <rpm:license>" + esc(x.License) + "</rpm:license>\n    <rpm:vendor>" + esc(x.Vendor) + "</rpm:vendor>\n" +
			"    <rpm:group>" + esc(x.Group) + "</rpm:group>\n    <rpm:buildhost>" + esc(x.BuildHost) + "</rpm:buildhost>\n" +
			"    <rpm:sourcerpm>" + esc(x.SourceRPM) + "</rpm:sourcerpm>\n" +
			fmt.Sprintf(`    <rpm:header-range start="%d" end="%d"/>`, x.HeaderStart, x.HeaderEnd) + "\n")
		var deps strings.Builder
		depEntries(&deps, "provides", x.Provides, false)
		var reqs []Dep
		for _, d := range x.Requires {
			if !selfRequire(x.Package, d) {
				reqs = append(reqs, d)
			}
		}
		depEntries(&deps, "requires", reqs, true)
		depEntries(&deps, "conflicts", x.Conflicts, false)
		depEntries(&deps, "obsoletes", x.Obsoletes, false)
		depEntries(&deps, "suggests", x.Suggests, false)
		depEntries(&deps, "enhances", x.Enhances, false)
		depEntries(&deps, "recommends", x.Recommends, false)
		depEntries(&deps, "supplements", x.Supplements, false)
		p.WriteString(deps.String())
		for _, fl := range x.Files {
			if primaryFile(fl.Path) {
				p.WriteString("    " + fileLine(fl) + "\n")
			}
		}
		p.WriteString("  </format>\n</package>\n")
		head := `<package pkgid="` + x.SHA256 + `" name="` + esc(x.Name) + `" arch="` + esc(x.Arch) + `">` + "\n  " + version(x.Package) + "\n"
		f.WriteString(head)
		for _, fl := range x.Files {
			f.WriteString("  " + fileLine(fl) + "\n")
		}
		f.WriteString("</package>\n")
		o.WriteString(head + "</package>\n")
	}
	p.WriteString("</metadata>\n")
	f.WriteString("</filelists>\n")
	o.WriteString("</otherdata>\n")
	return []byte(p.String()), []byte(f.String()), []byte(o.String())
}

func gz(b []byte) []byte {
	var out bytes.Buffer
	w, _ := gzip.NewWriterLevel(&out, gzip.BestCompression)
	w.Write(b)
	w.Close()
	return out.Bytes()
}

func hexSum(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

// WriteRepodata writes dir/repodata/ (primary, filelists, other, gzip, named by their sha256, and repomd.xml) for
// pkgs, sorted by name, arch and EVR so that the output does not depend on the order given. Timestamps are 0: the
// repodata is a function of the packages only.
func WriteRepodata(dir string, pkgs []RepoPackage, base string) error {
	sorted := append([]RepoPackage(nil), pkgs...)
	sort.Slice(sorted, func(i, j int) bool {
		a, b := sorted[i], sorted[j]
		if a.Name != b.Name {
			return a.Name < b.Name
		}
		if a.Arch != b.Arch {
			return a.Arch < b.Arch
		}
		return a.EVR() < b.EVR()
	})
	primary, filelists, other := documents(sorted, base)
	rd := filepath.Join(dir, "repodata")
	if err := os.MkdirAll(rd, 0o755); err != nil {
		return err
	}
	var repomd strings.Builder
	repomd.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` + "\n" +
		`<repomd xmlns="http://linux.duke.edu/metadata/repo" xmlns:rpm="http://linux.duke.edu/metadata/rpm">` + "\n  <revision>0</revision>\n")
	for _, d := range []struct {
		kind string
		raw  []byte
	}{{"primary", primary}, {"filelists", filelists}, {"other", other}} {
		z := gz(d.raw)
		name := hexSum(z) + "-" + d.kind + ".xml.gz"
		if err := os.WriteFile(filepath.Join(rd, name), z, 0o644); err != nil {
			return err
		}
		repomd.WriteString(`  <data type="` + d.kind + `">` + "\n" +
			`    <checksum type="sha256">` + hexSum(z) + "</checksum>\n" +
			`    <open-checksum type="sha256">` + hexSum(d.raw) + "</open-checksum>\n" +
			`    <location href="repodata/` + name + `"/>` + "\n    <timestamp>0</timestamp>\n" +
			fmt.Sprintf("    <size>%d</size>\n    <open-size>%d</open-size>\n  </data>\n", len(z), len(d.raw)))
	}
	repomd.WriteString("</repomd>\n")
	return os.WriteFile(filepath.Join(rd, "repomd.xml"), []byte(repomd.String()), 0o644)
}
