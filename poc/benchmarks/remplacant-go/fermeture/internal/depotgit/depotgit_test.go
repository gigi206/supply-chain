package depotgit

import (
	"bytes"
	"compress/zlib"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"testing"
)

// Valeurs relevées sur depot_tar et deflate_stocke de fermer.py (gelé à 2c396824), le 2026-12-04.
func TestTarEgalOracle(t *testing.T) {
	o := map[string]Objet{
		"0123456789abcdef0123456789abcdef01234567": {"blob", []byte("bonjour\n")},
		"fedcba9876543210fedcba9876543210fedcba98": {"tree", nil},
	}
	b := Tar(o, "89abcdef0123456789abcdef0123456789abcdef")
	s := sha256.Sum256(b)
	if len(b) != 10240 || hex.EncodeToString(s[:]) != "ae3b7ccb935aeb255ce741f7f631f244de4273bb0a4daf6485db6002fc396427" {
		t.Fatalf("tar différent de l'oracle : %d octets, %x", len(b), s)
	}
}

func TestDeflateStockeEgalOracleEtLisible(t *testing.T) {
	x := bytes.Repeat([]byte("x"), 70000)
	d := DeflateStocke(x)
	s := sha256.Sum256(d)
	if hex.EncodeToString(s[:]) != "6e6cf4eadb629e88ff434372a0270ffc441b30c22eee26221b47d805f34624f4" {
		t.Fatalf("deflate stocké différent de l'oracle : %x", s)
	}
	z, err := zlib.NewReader(bytes.NewReader(d))
	if err != nil {
		t.Fatal(err)
	}
	y, _ := io.ReadAll(z)
	if !bytes.Equal(x, y) {
		t.Fatal("relecture fausse")
	}
}

func TestLireTarRecalculeLesNoms(t *testing.T) {
	c := []byte("bonjour\n")
	n := NomObjet("blob", c)
	b := Tar(map[string]Objet{n: {"blob", c}}, n)
	o, err := LireTar(b)
	if err != nil || string(o[n].Contenu) != "bonjour\n" {
		t.Fatalf("relecture : %v", err)
	}
	faux := Tar(map[string]Objet{"0000000000000000000000000000000000000000": {"blob", c}}, n)
	if _, err := LireTar(faux); err == nil {
		t.Fatal("un objet qui ne suit pas son nom doit être refusé")
	}
}
