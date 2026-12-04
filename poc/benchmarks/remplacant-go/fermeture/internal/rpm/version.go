package rpm

import "strings"

func isAlnum(c byte) bool { return isDigit(c) || isAlpha(c) }
func isDigit(c byte) bool { return c >= '0' && c <= '9' }
func isAlpha(c byte) bool { return c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' }

// Vercmp is rpm's rpmvercmp (lib/rpmvercmp.c, rpm 4.16): segments of digits or letters, "~" before everything,
// "^" after the base version but before any other segment.
func Vercmp(a, b string) int {
	if a == b {
		return 0
	}
	i, j := 0, 0
	at := func(s string, k int) byte {
		if k < len(s) {
			return s[k]
		}
		return 0
	}
	for i < len(a) || j < len(b) {
		for i < len(a) && !isAlnum(a[i]) && a[i] != '~' && a[i] != '^' {
			i++
		}
		for j < len(b) && !isAlnum(b[j]) && b[j] != '~' && b[j] != '^' {
			j++
		}
		if at(a, i) == '~' || at(b, j) == '~' {
			if at(a, i) != '~' {
				return 1
			}
			if at(b, j) != '~' {
				return -1
			}
			i, j = i+1, j+1
			continue
		}
		if at(a, i) == '^' || at(b, j) == '^' {
			if i >= len(a) {
				return -1
			}
			if j >= len(b) {
				return 1
			}
			if a[i] != '^' {
				return 1
			}
			if b[j] != '^' {
				return -1
			}
			i, j = i+1, j+1
			continue
		}
		if i >= len(a) || j >= len(b) {
			break
		}
		s1, s2 := i, j
		num := isDigit(a[i])
		if num {
			for s1 < len(a) && isDigit(a[s1]) {
				s1++
			}
			for s2 < len(b) && isDigit(b[s2]) {
				s2++
			}
		} else {
			for s1 < len(a) && isAlpha(a[s1]) {
				s1++
			}
			for s2 < len(b) && isAlpha(b[s2]) {
				s2++
			}
		}
		if s2 == j {
			if num {
				return 1
			}
			return -1
		}
		x, y := a[i:s1], b[j:s2]
		if num {
			x, y = strings.TrimLeft(x, "0"), strings.TrimLeft(y, "0")
			if len(x) != len(y) {
				if len(x) > len(y) {
					return 1
				}
				return -1
			}
		}
		if c := strings.Compare(x, y); c != 0 {
			return c
		}
		i, j = s1, s2
	}
	if i >= len(a) && j >= len(b) {
		return 0
	}
	if i >= len(a) {
		return -1
	}
	return 1
}

// evr splits [epoch:]version[-release]; epoch "0" when absent.
func evr(s string) (e, v, r string) { return splitEVR(s) }

// CompareEVR orders two EVR strings; a missing release on either side is ignored, as rpm does for dependencies.
func CompareEVR(a, b string) int {
	ea, va, ra := evr(a)
	eb, vb, rb := evr(b)
	if c := Vercmp(ea, eb); c != 0 {
		return c
	}
	if c := Vercmp(va, vb); c != 0 {
		return c
	}
	if ra == "" || rb == "" {
		return 0
	}
	return Vercmp(ra, rb)
}

// Overlaps tells whether a provide meets a require of the same name (rpm's rpmdsCompare): unversioned on either
// side always meets; otherwise the two ranges must intersect.
func Overlaps(provide, require Dep) bool {
	pf, rf := provide.Flags&(SenseLess|SenseGreater|SenseEqual), require.Flags&(SenseLess|SenseGreater|SenseEqual)
	if pf == 0 || rf == 0 || provide.EVR == "" || require.EVR == "" {
		return true
	}
	sense := CompareEVR(provide.EVR, require.EVR)
	switch {
	case sense < 0:
		return pf&SenseGreater != 0 || rf&SenseLess != 0
	case sense > 0:
		return pf&SenseLess != 0 || rf&SenseGreater != 0
	}
	return pf&SenseEqual != 0 && rf&SenseEqual != 0 || pf&SenseLess != 0 && rf&SenseLess != 0 || pf&SenseGreater != 0 && rf&SenseGreater != 0
}
