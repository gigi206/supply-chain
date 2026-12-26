package rpm

import "testing"

// The seventeen defects (cadrage-dix-sept-defauts.md): a 64-bit directory index above 2^63 passed the bound and crashed closure.
func TestHugeDirectoryIndexRefused(t *testing.T) {
	read := func(index string) (Package, error) {
		return Read(rawRpm(rawTag{tagName, 6, "a\x00"}, rawTag{tagVersion, 6, "1\x00"}, rawTag{tagRelease, 6, "2\x00"}, rawTag{tagArch, 6, "noarch\x00"},
			rawTag{tagSourceRPM, 6, "a.src.rpm\x00"}, rawTag{tagDirIndexes, 5, index}, rawTag{tagBaseNames, 8, "f\x00"}, rawTag{tagDirNames, 8, "/d/\x00"}))
	}
	if p, err := read("\x00\x00\x00\x00\x00\x00\x00\x00"); err != nil || len(p.Files) != 1 || p.Files[0].Path != "/d/f" {
		t.Fatalf("%v %v", p, err)
	}
	for _, x := range []string{"\x80\x00\x00\x00\x00\x00\x00\x00", "\xff\xff\xff\xff\xff\xff\xff\xff", "\x00\x00\x00\x00\x00\x00\x00\x01"} {
		_, err := read(x)
		refusedWith(t, "index "+x, err, "file list inconsistent")
	}
}
