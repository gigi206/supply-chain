package tomlstrict

import "testing"

// Refusals never reached until then (cadrage-mutations.md, « 100 refus jamais atteints des lecteurs de formats »). The messages are those
// of Python 3.13's tomllib on the same texts.
func TestRefusalsAsTomllib(t *testing.T) {
	for _, s := range []string{
		"a = 'x'\n", "# x\n", "a = 1\n[b]\n", "[a]\n[[b]]\n", "[a.b]\n[a]\nc.d = 1\n", "a = \"\"\"x \\ \n y\"\"\"\n", "a = \"\\u00e0\"\n",
		"a = 2024-02-29\n", "a = {b.c = 1, b.d = 2}\n",
	} {
		if _, err := Read(s); err != nil {
			t.Errorf("%q: %v", s, err)
		}
	}
	for _, c := range [][2]string{
		{"a = 'x", `Expected "'" (at end of document)`},
		{"# \x01\n", `Found invalid character '\x01' (at line 1, column 3)`},
		{"a = 1\n[a]\n", "Cannot overwrite a value (at line 2, column 3)"},
		{"a = 1\n[[a.b]]\n", "Cannot overwrite a value (at line 2, column 6)"},
		{"[a]\n[[a]]\n", "Cannot overwrite a value (at line 2, column 4)"},
		{"[a.b]\n[a]\nb.c = 1\n", "Cannot redefine namespace ('a', 'b') (at line 3, column 8)"},
		{"a = 1\na.b = 2\n", "Cannot overwrite a value (at line 2, column 8)"},
		{"a = \"\"\"x \\ y\"\"\"\n", `Unescaped '\' in a string (at line 1, column 12)`},
		{"a = \"\\u00g0\"\n", "Invalid hex value (at line 1, column 8)"},
		{"a = \"\\ud800\"\n", "Escaped character is not a Unicode scalar value (at line 1, column 12)"},
		{"a = 2023-02-30\n", "Invalid date or datetime (at line 1, column 5)"},
		{"a = {b = {c = 1}, b.d = 2}\n", "Cannot mutate immutable namespace ('b', 'd') (at line 1, column 26)"},
		{"a = {b = 1, b.c = 2}\n", "Cannot overwrite a value (at line 1, column 20)"},
		{"a = {b = 1, b = 2}\n", "Duplicate inline table key 'b' (at line 1, column 18)"},
	} {
		if v, err := Read(c[0]); err == nil || err.Error() != c[1] {
			t.Errorf("%q: %q expected, got %v %v", c[0], c[1], v, err)
		}
	}
}
