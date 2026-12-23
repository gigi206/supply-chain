package closure

import (
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"fmt"
	"hash/crc32"
	"os"
	"path/filepath"
	"reflect"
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

// debPocket is one repository of a fake deb closure: its InRelease fields, the index files it lists, and one package.
type debPocket struct{ id, suite, release, indexes, pkg string }

// fetchPockets closes a lockfile of these repositories with a table for a network; it returns the result and the distro of each package.
func fetchPockets(t *testing.T, ps []debPocket) (*Result, map[string]string, []string) {
	t.Helper()
	lock, pkgs := "lockfileVersion: 1\nlockfileVendor: debian\nrepositories:\n", "packages:\n"
	files := map[string][]byte{}
	for _, p := range ps {
		deb, base := []byte("deb "+p.pkg), "https://deb.example/"+p.id
		pool := "pool/" + p.pkg + "_1_amd64.deb"
		pk := []byte(fmt.Sprintf("Package: %s\nVersion: 1\nArchitecture: amd64\nFilename: %s\nSize: %d\nSHA256: %s\n", p.pkg, pool, len(deb), digest.SHA256(deb)))
		var z bytes.Buffer
		w := gzip.NewWriter(&z)
		w.Write(pk)
		w.Close()
		rel := "-----BEGIN PGP SIGNED MESSAGE-----\nHash: SHA256\n\n" + p.release + "SHA256:\n"
		for n, b := range map[string][]byte{"Packages": pk, "Packages.gz": z.Bytes(), "Packages.xz": storedXZ(pk)} {
			if n == "Packages" || strings.Contains(p.indexes, n) {
				rel += fmt.Sprintf(" %s %d main/binary-amd64/%s\n", digest.SHA256(b), len(b), n)
				files[base+"/dists/"+p.suite+"/main/binary-amd64/"+n] = b
			}
		}
		rel += "-----BEGIN PGP SIGNATURE-----\n\nAAAA\n-----END PGP SIGNATURE-----\n"
		files[base+"/dists/"+p.suite+"/InRelease"], files[base+"/"+pool] = []byte(rel), deb
		lock += "- id: " + p.id + "\n  url: " + base + "\n  suite: " + p.suite + "\n  components: main\n  architectures: amd64\n  inrelease: sha256:" + digest.SHA256([]byte(rel)) + "\n"
		pkgs += "- repository: " + p.id + "\n  name: " + p.pkg + "\n  version: '1'\n  architecture: amd64\n  filename: " + pool + "\n  checksum: sha256:" + digest.SHA256(deb) +
			fmt.Sprintf("\n  size: '%d'\n", len(deb))
	}
	src := t.TempDir()
	os.WriteFile(filepath.Join(src, "debs.lock.yaml"), []byte(lock+pkgs), 0o644)
	r, err := Fetch(src, filepath.Join(t.TempDir(), "out"), []lockfiles.Package{{Type: "deb", Path: "."}}, Options{Net: falsy{network.New([]string{"deb.example"}), files}})
	if err != nil {
		t.Fatal(err)
	}
	distro := map[string]string{}
	for _, e := range r.Completed {
		_, n, _ := strings.Cut(e.Name, "/")
		distro[n], _ = e.Qualif.Get("distro")
	}
	return r, distro, r.F.DistroUnknown
}

// storedXZ is an .xz of b made of uncompressed LZMA2 chunks, without check: the least the reader of internal/xz takes.
func storedXZ(b []byte) []byte {
	crc := func(x []byte) []byte { return binary.LittleEndian.AppendUint32(nil, crc32.ChecksumIEEE(x)) }
	vli := func(n int) (r []byte) {
		for ; n >= 0x80; n >>= 7 {
			r = append(r, byte(n)|0x80)
		}
		return append(r, byte(n))
	}
	out := append([]byte{0xfd, '7', 'z', 'X', 'Z', 0, 0, 0}, crc([]byte{0, 0})...)
	h := []byte{2, 0, 0x21, 1, 0, 0, 0, 0}
	data := append([]byte{1, byte((len(b) - 1) >> 8), byte(len(b) - 1)}, b...)
	data = append(data, 0)
	unpadded := len(h) + 4 + len(data)
	block := append(append(append([]byte(nil), h...), crc(h)...), data...)
	for len(block)%4 != 0 {
		block = append(block, 0)
	}
	idx := append(append([]byte{0, 1}, vli(unpadded)...), vli(len(b))...)
	for len(idx)%4 != 0 {
		idx = append(idx, 0)
	}
	idx = append(idx, crc(idx)...)
	foot := binary.LittleEndian.AppendUint32(nil, uint32(len(idx)/4-1))
	foot = append(foot, 0, 0)
	return append(append(append(append(append(out, block...), idx...), crc(foot)...), foot...), 'Y', 'Z')
}

// TestDebPockets: the other repositories of a release (updates, security, backports) list Packages.xz without Packages.gz; the
// backports state no version and take the number of the release they extend, from its own InRelease in the same lockfile.
func TestDebPockets(t *testing.T) {
	const base, back = "Origin: Debian\nSuite: stable\nVersion: 13.7\nCodename: trixie\n", "Origin: Debian Backports\nSuite: stable-backports\nCodename: trixie-backports\n"
	all := "Packages.gz Packages.xz"
	pockets := []debPocket{{"back", "trixie-backports", back, "Packages.xz", "d"}, {"main", "trixie", base, all, "a"},
		{"upd", "trixie-updates", "Origin: Debian\nSuite: stable-updates\nVersion: 13-updates\nCodename: trixie-updates\n", "Packages.xz", "b"},
		{"sec", "trixie-security", "Origin: Debian\nSuite: stable-security\nVersion: 13\nCodename: trixie-security\n", "Packages.xz", "c"}, {"gz", "sid", "Origin: Debian\nSuite: unstable\nCodename: sid\n", "Packages.gz", "e"}}
	r, distro, unknown := fetchPockets(t, pockets)
	if len(r.F.Refusal) != 0 || len(unknown) != 0 {
		t.Errorf("refused %v, unknown %v", r.F.Refusal, unknown)
	}
	if want := map[string]string{"a": "debian-13", "b": "debian-13", "c": "debian-13", "d": "debian-13", "e": "debian-unstable"}; !reflect.DeepEqual(distro, want) {
		t.Errorf("distro %v", distro)
	}
	// backports alone, or beside another release: unknown, and named
	for _, ps := range [][]debPocket{pockets[:1], {pockets[0], {"old", "bookworm", "Origin: Debian\nSuite: oldstable\nVersion: 12.15\nCodename: bookworm\n", all, "a"}}} {
		_, distro, unknown = fetchPockets(t, ps)
		if distro["d"] != "trixie-backports" || !reflect.DeepEqual(unknown, []string{"back: trixie-backports"}) {
			t.Errorf("backports without trixie: %v, unknown %v", distro, unknown)
		}
	}
	// no index at all: refused
	if r, _, _ = fetchPockets(t, []debPocket{{"main", "trixie", base, "", "a"}}); len(r.F.Refusal) != 1 || !strings.Contains(r.F.Refusal[0].Reason, "absent from the InRelease") {
		t.Errorf("no index: %v", r.F.Refusal)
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
