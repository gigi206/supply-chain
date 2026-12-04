// Package value holds the values read from lockfiles (JSON, YAML, TOML), in file order.
//
// A value is one of: nil, string, bool, Number, Date, []any, *Object. The key order of an object is that of the
// file: the readers depend on it (first entry kept, first refusal), like Python dictionaries.
package value

import (
	"math"
	"strconv"
	"strings"
)

// Object is an ordered dictionary with no duplicate keys.
type Object struct {
	keys []string
	vals map[string]any
}

// NewObject returns an empty object.
func NewObject() *Object { return &Object{vals: map[string]any{}} }

// Add sets k; it returns false if the key already exists (nothing is changed).
func (o *Object) Add(k string, v any) bool {
	if _, ok := o.vals[k]; ok {
		return false
	}
	o.keys = append(o.keys, k)
	o.vals[k] = v
	return true
}

// Set sets or replaces k, keeping its position if it existed.
func (o *Object) Set(k string, v any) {
	if !o.Add(k, v) {
		o.vals[k] = v
	}
}

// Lookup returns the value of k and whether it is present.
func (o *Object) Lookup(k string) (any, bool) {
	if o == nil {
		return nil, false
	}
	v, ok := o.vals[k]
	return v, ok
}

// Get returns the value of k, or nil (like Python's dict.get).
func (o *Object) Get(k string) any {
	v, _ := o.Lookup(k)
	return v
}

// A reports whether k is present.
func (o *Object) A(k string) bool {
	_, ok := o.Lookup(k)
	return ok
}

// Keys returns the keys in file order.
func (o *Object) Keys() []string {
	if o == nil {
		return nil
	}
	return append([]string(nil), o.keys...)
}

// Len returns the number of keys.
func (o *Object) Len() int {
	if o == nil {
		return 0
	}
	return len(o.keys)
}

// Remove deletes k and returns its value (like dict.pop).
func (o *Object) Remove(k string) (any, bool) {
	v, ok := o.vals[k]
	if !ok {
		return nil, false
	}
	delete(o.vals, k)
	for i, c := range o.keys {
		if c == k {
			o.keys = append(o.keys[:i:i], o.keys[i+1:]...)
			break
		}
	}
	return v, true
}

// Number is a JSON or TOML number, kept in its written form.
type Number struct {
	Text  string
	Float bool
}

// Integer returns the integer value, if the number is one.
func (n Number) Integer() (int64, bool) {
	if !n.Float {
		i, err := strconv.ParseInt(n.Text, 10, 64)
		return i, err == nil
	}
	f, err := strconv.ParseFloat(n.Text, 64)
	if err != nil || f != math.Trunc(f) || math.IsInf(f, 0) {
		return 0, false
	}
	return int64(f), true
}

// Date is a TOML date or time, kept in its written form.
type Date struct{ Text string }

// EqualInt reports whether v equals n in the sense of Python equality (2.0 == 2, True == 1).
func EqualInt(v any, n int64) bool {
	switch x := v.(type) {
	case Number:
		i, ok := x.Integer()
		return ok && i == n
	case bool:
		return (x && n == 1) || (!x && n == 0)
	}
	return false
}

// Str returns v if it is a string.
func Str(v any) (string, bool) {
	s, ok := v.(string)
	return s, ok
}

// Truthy reports whether v is "true" in the Python sense (bool(v)).
func Truthy(v any) bool {
	switch x := v.(type) {
	case nil:
		return false
	case bool:
		return x
	case string:
		return x != ""
	case Number:
		f, err := strconv.ParseFloat(x.Text, 64)
		return err != nil || f != 0
	case []any:
		return len(x) > 0
	case *Object:
		return x.Len() > 0
	case Date:
		return true
	}
	return true
}

// Equal compares two values in the sense of Python's == (key order has no effect).
func Equal(a, b any) bool {
	switch x := a.(type) {
	case nil:
		return b == nil
	case string:
		y, ok := b.(string)
		return ok && x == y
	case bool:
		switch y := b.(type) {
		case bool:
			return x == y
		case Number:
			return EqualInt(y, map[bool]int64{true: 1, false: 0}[x])
		}
		return false
	case Number:
		switch y := b.(type) {
		case Number:
			fx, e1 := strconv.ParseFloat(x.Text, 64)
			fy, e2 := strconv.ParseFloat(y.Text, 64)
			if !x.Float && !y.Float {
				return strings.TrimLeft(x.Text, "+") == strings.TrimLeft(y.Text, "+")
			}
			return e1 == nil && e2 == nil && fx == fy
		case bool:
			return Equal(y, x)
		}
		return false
	case Date:
		y, ok := b.(Date)
		return ok && x == y
	case []any:
		y, ok := b.([]any)
		if !ok || len(x) != len(y) {
			return false
		}
		for i := range x {
			if !Equal(x[i], y[i]) {
				return false
			}
		}
		return true
	case *Object:
		y, ok := b.(*Object)
		if !ok || x.Len() != y.Len() {
			return false
		}
		for _, k := range x.keys {
			v, ok := y.Lookup(k)
			if !ok || !Equal(x.vals[k], v) {
				return false
			}
		}
		return true
	}
	return false
}

// List returns a list of strings as a value.
func List(l []string) []any {
	r := make([]any, len(l))
	for i, s := range l {
		r[i] = s
	}
	return r
}

// Of builds an object from key, value pairs, in the given order.
func Of(pairs ...any) *Object {
	o := NewObject()
	for i := 0; i+1 < len(pairs); i += 2 {
		o.Add(pairs[i].(string), pairs[i+1])
	}
	return o
}
