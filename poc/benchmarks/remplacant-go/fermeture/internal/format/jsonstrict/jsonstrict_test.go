package jsonstrict

import "testing"

func TestDuplicateKeyRefused(t *testing.T) {
	if _, err := Unmarshal([]byte(`{"a": 1, "a": 2}`)); err == nil {
		t.Fatal("clé en double acceptée")
	}
}

// Python's json.dumps(v, indent=1, ensure_ascii=False) on the same value.
func TestWriteLikePython(t *testing.T) {
	v, err := Unmarshal([]byte(`{"b": [1, {"é": "x\u0001\"<"}], "a": {}, "c": []}`))
	if err != nil {
		t.Fatal(err)
	}
	expected := "{\n \"b\": [\n  1,\n  {\n   \"é\": \"x\\u0001\\\"<\"\n  }\n ],\n \"a\": {},\n \"c\": []\n}"
	if s := string(Marshal(v, Options{Indent: 1})); s != expected {
		t.Fatalf("écriture :\n%s", s)
	}
}
