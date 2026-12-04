package rpm

import "testing"

func TestVercmp(t *testing.T) {
	for _, c := range []struct {
		a, b string
		want int
	}{{"1.0", "1.0", 0}, {"1.0", "2.0", -1}, {"2.34", "2.4", 1}, {"1.0~rc1", "1.0", -1}, {"1.0^git1", "1.0", 1},
		{"1.0^git1", "1.0.1", -1}, {"1.0a", "1.0", 1}, {"1.010", "1.9", 1}, {"a", "1", -1}, {"1.0", "1.0.0", -1}} {
		if g := Vercmp(c.a, c.b); g != c.want {
			t.Errorf("%s vs %s: %d, want %d", c.a, c.b, g, c.want)
		}
	}
}

func TestRichAndOverlaps(t *testing.T) {
	set := map[string][]int{"gcc": {1}, "glibc": {2}, "redhat-rpm-config": {3}}
	sat := func(d Dep) []int { return set[d.Name] }
	if h, ok, _, err := EvalRich("(gcc >= 11 with gcc < 12)", sat); err != nil || !ok || len(h) != 1 {
		t.Fatalf("with: %v %v %v", h, ok, err)
	}
	if h, ok, _, _ := EvalRich("(absent if redhat-rpm-config)", sat); ok || h != nil {
		t.Fatal("if with a present condition must require the absent package")
	}
	if _, ok, _, _ := EvalRich("(absent if not-there)", sat); !ok {
		t.Fatal("if with an absent condition is satisfied")
	}
	set["glibc-gconv-extra(x86-64)"] = []int{4}
	if h, ok, _, err := EvalRich("(glibc-gconv-extra(x86-64) = 2.34-231.el9_7.10 if redhat-rpm-config)", sat); err != nil || !ok || len(h) != 1 {
		t.Fatalf("name with parentheses: %v %v %v", h, ok, err)
	}
	if _, _, _, err := EvalRich("(a or b and c)", sat); err == nil {
		t.Fatal("mixed operators accepted")
	}
	if !Overlaps(Dep{Name: "x", Flags: SenseEqual, EVR: "0:1.2-3"}, Dep{Name: "x", Flags: SenseGreater | SenseEqual, EVR: "1.2"}) {
		t.Fatal("= 1.2-3 meets >= 1.2")
	}
	if Overlaps(Dep{Name: "x", Flags: SenseEqual, EVR: "1.1"}, Dep{Name: "x", Flags: SenseGreater | SenseEqual, EVR: "1.2"}) {
		t.Fatal("= 1.1 does not meet >= 1.2")
	}
}
