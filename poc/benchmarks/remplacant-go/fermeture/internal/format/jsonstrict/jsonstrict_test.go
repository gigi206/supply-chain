package jsonstrict

import "testing"

func TestCleEnDoubleRefusee(t *testing.T) {
	if _, err := Lire([]byte(`{"a": 1, "a": 2}`)); err == nil {
		t.Fatal("clé en double acceptée")
	}
}

// json.dumps(v, indent=1, ensure_ascii=False) de Python sur la même valeur.
func TestEcritureCommePython(t *testing.T) {
	v, err := Lire([]byte(`{"b": [1, {"é": "x\u0001\"<"}], "a": {}, "c": []}`))
	if err != nil {
		t.Fatal(err)
	}
	attendu := "{\n \"b\": [\n  1,\n  {\n   \"é\": \"x\\u0001\\\"<\"\n  }\n ],\n \"a\": {},\n \"c\": []\n}"
	if s := string(Ecrire(v, Options{Retrait: 1})); s != attendu {
		t.Fatalf("écriture :\n%s", s)
	}
}
