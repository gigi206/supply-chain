package closure

import (
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"closure/internal/common"
	"closure/internal/digest"
	"closure/internal/lockfiles"
	"closure/internal/network"
)

// TestDebIdentity: the purl of a verified deb takes its distribution from the pinned InRelease and its source package from the index,
// in the SBOM and in closure.json; without a Version in the InRelease the suite stays, and the gap is named (cadrage-noms-sbom.md).
func TestDebIdentity(t *testing.T) {
	for _, c := range []struct{ release, distro, unknown string }{
		{"Origin: Debian\nSuite: stable\nVersion: 13.7\nCodename: trixie\n", "debian-13", ""},
		{"Origin: Debian\nSuite: trixie\nCodename: trixie\n", "trixie", "main: trixie"},
	} {
		deb := []byte("not a real archive")
		const pool, base = "pool/main/g/glibc/libc6_2.41-12_amd64.deb", "https://deb.example/debian"
		pk := []byte(fmt.Sprintf("Package: libc6\nSource: glibc\nVersion: 2.41-12\nArchitecture: amd64\nFilename: %s\nSize: %d\nSHA256: %s\n", pool, len(deb), digest.SHA256(deb)))
		var z bytes.Buffer
		w := gzip.NewWriter(&z)
		w.Write(pk)
		w.Close()
		sum := func(b []byte, n string) string {
			return fmt.Sprintf(" %s %d main/binary-amd64/%s\n", digest.SHA256(b), len(b), n)
		}
		xz := []byte("xz")
		rel := []byte("-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\n" + c.release + "SHA256:\n" + sum(pk, "Packages") + sum(z.Bytes(), "Packages.gz") + sum(xz, "Packages.xz") +
			"-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n")
		src, out := t.TempDir(), filepath.Join(t.TempDir(), "out")
		os.WriteFile(filepath.Join(src, "debs.lock.yaml"), []byte("lockfileVersion: 1\nlockfileVendor: debian\nrepositories:\n- id: main\n  url: "+base+"\n  suite: trixie\n  components: main\n"+
			"  architectures: amd64\n  inrelease: sha256:"+digest.SHA256(rel)+"\npackages:\n- repository: main\n  name: libc6\n  version: 2.41-12\n  architecture: amd64\n  filename: "+pool+
			"\n  checksum: sha256:"+digest.SHA256(deb)+fmt.Sprintf("\n  size: %d\n", len(deb))), 0o644)
		net := falsy{network.New([]string{"deb.example"}), map[string][]byte{base + "/" + pool: deb, base + "/dists/trixie/InRelease": rel,
			base + "/dists/trixie/main/binary-amd64/Packages.gz": z.Bytes(), base + "/dists/trixie/main/binary-amd64/Packages.xz": xz}}
		var logged []string
		r, err := Fetch(src, out, []lockfiles.Package{{Type: "deb", Path: "."}}, Options{Net: net, Log: func(s string) { logged = append(logged, s) }})
		if err != nil || len(r.F.Refusal) != 0 {
			t.Fatalf("%v %+v", err, r)
		}
		want := "pkg:deb/debian/libc6@2.41-12?arch=amd64&distro=" + c.distro + "&upstream=glibc"
		if got := common.Purl(r.Completed[0]); got != want {
			t.Errorf("purl %s, want %s", got, want)
		}
		for _, f := range []string{"bom.json", "bom.spdx.json", "closure.json"} {
			b, _ := os.ReadFile(filepath.Join(out, f))
			if !strings.Contains(string(b), want) {
				t.Errorf("%s without %s", f, want)
			}
			if f != "closure.json" && strings.Contains(string(b), "distribution-unknown") != (c.unknown != "") {
				t.Errorf("%s: gap on the distribution, want %q", f, c.unknown)
			}
		}
		if n := strings.Count(strings.Join(logged, "\n"), "distribution unknown"); n != map[bool]int{true: 1, false: 0}[c.unknown != ""] {
			t.Errorf("log: %q", logged)
		}
	}
}

// TestRpmUpstream: the source rpm named by the verified header goes beside the purl, which stays Hermeto's.
func TestRpmUpstream(t *testing.T) {
	b := testRpm(t)
	e, err := common.NewEntry("rpm", "x", nil, "registry", common.Opts{URL: common.S("https://r/x.rpm"), Qualif: map[string]string{"arch": "noarch", "repository_id": "baseos"}})
	if err != nil {
		t.Fatal(err)
	}
	if e, err = rpmIdentity(e, b, "https://r/x.rpm"); err != nil {
		t.Fatal(err)
	}
	if e.Upstream != "x-1.0-1.el9.src.rpm" || strings.Contains(common.Purl(e), "upstream") {
		t.Errorf("%q %s", e.Upstream, common.Purl(e))
	}
}

// testRpm is the smallest rpm the header reader takes: a lead, an empty signature header, and a header with a few string tags.
func testRpm(t *testing.T) []byte {
	t.Helper()
	header := func(tags map[uint32]string, order []uint32) []byte {
		var idx, data []byte
		for _, k := range order {
			for _, v := range []uint32{k, 6, uint32(len(data)), 1} {
				idx = binary.BigEndian.AppendUint32(idx, v)
			}
			data = append(append(data, tags[k]...), 0)
		}
		h := []byte{0x8e, 0xad, 0xe8, 1, 0, 0, 0, 0}
		h = binary.BigEndian.AppendUint32(h, uint32(len(order)))
		h = binary.BigEndian.AppendUint32(h, uint32(len(data)))
		return append(append(h, idx...), data...)
	}
	lead := make([]byte, 96)
	copy(lead, []byte{0xed, 0xab, 0xee, 0xdb})
	b := append(lead, header(nil, nil)...)
	return append(b, header(map[uint32]string{1000: "libx", 1001: "1.0", 1002: "1.el9", 1011: "Rocky Enterprise Software Foundation", 1022: "noarch", 1044: "x-1.0-1.el9.src.rpm"},
		[]uint32{1000, 1001, 1002, 1011, 1022, 1044})...)
}
