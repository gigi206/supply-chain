package debian

import (
	"math/rand"
	"os/exec"
	"strings"
	"testing"
)

func TestCompareFixed(t *testing.T) {
	for _, c := range [][3]string{{"1.0~rc1", "1.0", "<"}, {"1:0.9", "2.0", ">"}, {"1.0-1", "1.0-1+b1", "<"}, {"2.34", "2.4", ">"},
		{"1.0a", "1.0", ">"}, {"1.00", "1.0", "="}, {"1.0~~", "1.0~", "<"}} {
		a, _ := ParseVersion(c[0])
		b, _ := ParseVersion(c[1])
		got := map[bool]string{true: "<", false: ">"}[Compare(a, b) < 0]
		if Compare(a, b) == 0 {
			got = "="
		}
		if got != c[2] {
			t.Errorf("%s %s %s: got %s", c[0], c[2], c[1], got)
		}
	}
}

// TestCompareAgainstDpkg compares the ordering with dpkg --compare-versions on tricky and random versions.
func TestCompareAgainstDpkg(t *testing.T) {
	dpkg, err := exec.LookPath("dpkg")
	if err != nil {
		t.Skip("no dpkg to compare with")
	}
	vs := []string{"1.0", "1.0-1", "1.0~rc1", "1.0~~", "1.0~", "1.0+b1", "1:0.9", "0:1.0", "1.0a", "1.0.0", "1.00",
		"2.72-3.1", "1:1.17-4", "13.8+deb13u7", "4:14.2.0-1", "14.2.0-19", "1.22.22", "1.0-1~bpo1", "1.0-1+b2", "1.0.1~a-1",
		"2.41.5-0+deb13u1", "1:2.41.5-0+deb13u1", "9.7-3", "0.5.12-12", "1.2.3a~b-0", "10", "9", "1.0-a", "1.0-10", "1.0-9"}
	rng := rand.New(rand.NewSource(3))
	alpha := "0123456789.+~ab"
	for len(vs) < 400 {
		var b strings.Builder
		b.WriteByte(byte('0' + rng.Intn(10)))
		for i := rng.Intn(6); i > 0; i-- {
			b.WriteByte(alpha[rng.Intn(len(alpha))])
		}
		if rng.Intn(2) == 0 {
			b.WriteString("-" + string(rune('0'+rng.Intn(10))) + strings.Repeat("~", rng.Intn(2)))
		}
		vs = append(vs, b.String())
	}
	for k := 0; k < 600; k++ {
		a, b := vs[rng.Intn(len(vs))], vs[rng.Intn(len(vs))]
		va, err1 := ParseVersion(a)
		vb, err2 := ParseVersion(b)
		if err1 != nil || err2 != nil {
			continue
		}
		c := Compare(va, vb)
		lt := exec.Command(dpkg, "--compare-versions", a, "lt", b).Run() == nil
		eq := exec.Command(dpkg, "--compare-versions", a, "eq", b).Run() == nil
		if (c < 0) != lt || (c == 0) != eq {
			t.Fatalf("%s vs %s: Compare %d, dpkg lt=%v eq=%v", a, b, c, lt, eq)
		}
	}
}

func TestRelationsAndEdges(t *testing.T) {
	g, err := ParseRelations("libc6 (>= 2.36), debconf (>= 0.5) | debconf-2.0, perl:any")
	if err != nil || len(g) != 3 || g[1][1].Name != "debconf-2.0" || g[2][0].ArchQ != "any" {
		t.Fatalf("%v %v", g, err)
	}
	if _, err := ParseRelations("foo [amd64]"); err == nil {
		t.Fatal("architecture restriction accepted")
	}
	v := func(s string) Version { x, _ := ParseVersion(s); return x }
	set := []Package{
		{Name: "app", Version: v("1"), Depends: [][]Relation{{{Name: "libc6", Op: ">=", Version: v("2.36")}}, {{Name: "awk"}}}},
		{Name: "libc6", Version: v("2.41-12")},
		{Name: "mawk", Version: v("1.3.4"), Provides: [][]Relation{{{Name: "awk"}}}},
	}
	e, u := Edges(set)
	if len(e) != 2 || e[0].To != 1 || e[1].To != 2 || len(u) != 0 {
		t.Fatalf("%v %v", e, u)
	}
	set[1].Version = v("2.30-1")
	if _, u := Edges(set); len(u) != 1 {
		t.Fatalf("unsatisfied version not reported: %v", u)
	}
}

func TestCopyrightLicenses(t *testing.T) {
	c := "Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: x\n\n" +
		"Files: *\nCopyright: a\nLicense: GPL-2+\n\nFiles: lib/*\nCopyright: b\nLicense: GPL-3+ with GCC-exception-3.1 exception\n\n" +
		"Files: doc/*\nCopyright: c\nLicense: GPL-1+ or Artistic\n\nLicense: GPL-2+\n text\n"
	l, ok := CopyrightLicenses([]byte(c))
	if !ok || strings.Join(l, ";") != "GPL-1+ or Artistic;GPL-2.0-or-later;GPL-3.0-or-later WITH GCC-exception-3.1" {
		t.Fatalf("%v %v", l, ok)
	}
	if _, ok := CopyrightLicenses([]byte("This package was debianized by ...\n")); ok {
		t.Fatal("free-text copyright read as DEP-5")
	}
}

// TestDistribution: the distro qualifier comes from the Version of the InRelease (cadrage-noms-sbom.md, point 2), and is unknown
// without it, or when the repository is not the vendor's own.
func TestDistribution(t *testing.T) {
	for _, c := range [][3]string{
		{"debian", "Origin: Debian\nSuite: stable\nVersion: 13.7\nCodename: trixie\n", "debian-13"},
		{"debian", "Origin: Debian\nSuite: stable-security\nVersion: 13\nCodename: trixie-security\n", "debian-13"},
		{"ubuntu", "Origin: Ubuntu\nSuite: noble-security\nVersion: 24.04\nCodename: noble\n", "ubuntu-24.04"},
		{"debian", "Origin: Debian\nSuite: stable-updates\nVersion: 13-updates\nCodename: trixie-updates\n", "debian-13"},
		{"debian", "Origin: Debian\nSuite: proposed-updates\nVersion: 13-updates\nCodename: trixie-proposed-updates\n", "debian-13"},
		{"debian", "Origin: Debian\nSuite: x\nVersion: 13-other\nCodename: x\n", ""},
		{"debian", "Origin: Debian\nSuite: unstable\nCodename: sid\n", "debian-unstable"},
		{"debian", "Origin: Debian\nSuite: testing\nCodename: forky\n", "debian-forky"},
		{"debian", "Origin: Debian\nSuite: testing-updates\nCodename: forky-updates\n", ""},
		{"debian", "Origin: Debian\nSuite: testing\nCodename: a&b\n", ""},
		{"ubuntu", "Origin: Ubuntu\nSuite: unstable\nCodename: x\n", ""},
		{"debian", "Origin: Debian Backports\nSuite: stable-backports\nCodename: trixie-backports\n", ""},
		{"debian", "Origin: Example\nSuite: stable\nVersion: 13.7\nCodename: trixie\n", ""},
		{"debian", "Suite: stable\nVersion: 13.7\nCodename: trixie\n", ""},
		{"debian", "Origin: Debian\nVersion: 13&x=1\nCodename: trixie\n", ""},
		{"debian", "Origin: Debian\nVersion: 13.\nCodename: trixie\n", ""},
	} {
		ps, err := ParseParagraphs(strings.NewReader(c[1]))
		if err != nil || len(ps) != 1 {
			t.Fatal(err)
		}
		if got := Distribution(c[0], ps[0]); got != c[2] {
			t.Errorf("%s %q: got %q, want %q", c[0], c[1], got, c[2])
		}
	}
}

// TestUpstream: the source package, when it is not the package itself, with its version when the index gives one.
func TestUpstream(t *testing.T) {
	for _, c := range [][3]string{{"libc6", "glibc", "glibc"}, {"binutils", "", ""}, {"binutils", "binutils", ""},
		{"gcc", "gcc-defaults (1.220)", "gcc-defaults@1.220"}, {"perl", "perl (5.40.1-6)", "perl@5.40.1-6"}} {
		if got := (Package{Name: c[0], Source: c[1]}).Upstream(); got != c[2] {
			t.Errorf("%s %q: got %q, want %q", c[0], c[1], got, c[2])
		}
	}
}
