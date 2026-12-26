package debian

import (
	"strings"
	"testing"
)

// The seventeen defects (cadrage-dix-sept-defauts.md): the size of a Release line is a decimal number, whole.
func TestReleaseSizeDecimalOnly(t *testing.T) {
	read := func(size string) (map[string]IndexFile, error) {
		ps, err := ParseParagraphs(strings.NewReader("SHA256:\n " + strings.Repeat("a", 64) + " " + size + " main/Packages\n"))
		if err != nil {
			t.Fatal(err)
		}
		return ReleaseSHA256(ps[0])
	}
	for size, want := range map[string]int64{"0": 0, "12": 12, "010": 10, "9223372036854775807": 1<<63 - 1} {
		if m, err := read(size); err != nil || m["main/Packages"].Size != want {
			t.Errorf("%s: %v %v", size, m, err)
		}
	}
	for _, size := range []string{"12abc", "0x10", "0b1", "0o7", "1_0", "+12", "-1", "9223372036854775808"} {
		_, err := read(size)
		refusedWith(t, size, err, "size unreadable")
	}
}
