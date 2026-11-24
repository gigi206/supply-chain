package main

import (
	"crypto/ecdsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"os"
)

const (
	typeCharge = "application/vnd.in-toto+json"
	typeBundle = "application/vnd.dev.sigstore.bundle.v0.3+json"
)

// pae : encodage de pré-authentification DSSE, ce qui est signé.
func pae(charge []byte) []byte {
	return append(fmt.Appendf(nil, "DSSEv1 %d %s %d ", len(typeCharge), typeCharge, len(charge)), charge...)
}

type signatureDSSE struct {
	Sig string `json:"sig"`
}

type enveloppe struct {
	Payload     string          `json:"payload"`
	PayloadType string          `json:"payloadType"`
	Signatures  []signatureDSSE `json:"signatures"`
}

type bundle struct {
	MediaType            string `json:"mediaType"`
	VerificationMaterial struct {
		PublicKey struct {
			Hint string `json:"hint"`
		} `json:"publicKey"`
	} `json:"verificationMaterial"`
	DsseEnvelope enveloppe `json:"dsseEnvelope"`
}

func lireClePublique(chemin string) (*ecdsa.PublicKey, error) {
	b, err := os.ReadFile(chemin)
	if err != nil {
		return nil, err
	}
	p, reste := pem.Decode(b)
	if p == nil || p.Type != "PUBLIC KEY" || len(reste) != 0 {
		return nil, fmt.Errorf("clé publique : PEM « PUBLIC KEY » seul attendu")
	}
	k, err := x509.ParsePKIXPublicKey(p.Bytes)
	if err != nil {
		return nil, err
	}
	e, ok := k.(*ecdsa.PublicKey)
	if !ok || e.Curve.Params().BitSize != 256 {
		return nil, fmt.Errorf("clé publique : ECDSA P-256 attendue")
	}
	return e, nil
}

func verifier(k *ecdsa.PublicKey, charge, sig []byte) bool {
	h := sha256.Sum256(pae(charge))
	return ecdsa.VerifyASN1(k, h[:], sig)
}

// assembler : bundle Sigstore v0.3, seulement si la signature se vérifie avec la clé épinglée dans la configuration.
func assembler(k *ecdsa.PublicKey, charge, sig []byte) ([]byte, error) {
	if !verifier(k, charge, sig) {
		return nil, fmt.Errorf("signature refusée par la clé épinglée")
	}
	der, err := x509.MarshalPKIXPublicKey(k)
	if err != nil {
		return nil, err
	}
	h := sha256.Sum256(der)
	b := bundle{MediaType: typeBundle}
	b.VerificationMaterial.PublicKey.Hint = base64.StdEncoding.EncodeToString(h[:])
	b.DsseEnvelope = enveloppe{base64.StdEncoding.EncodeToString(charge), typeCharge, []signatureDSSE{{base64.StdEncoding.EncodeToString(sig)}}}
	return json.Marshal(b)
}

// ouvrir : charge d'un bundle, seulement si sa signature est celle de la clé épinglée.
func ouvrir(k *ecdsa.PublicKey, brut []byte) ([]byte, error) {
	var b bundle
	if err := json.Unmarshal(brut, &b); err != nil {
		return nil, err
	}
	e := b.DsseEnvelope
	if b.MediaType != typeBundle || e.PayloadType != typeCharge || len(e.Signatures) != 1 {
		return nil, fmt.Errorf("bundle inattendu")
	}
	charge, err := base64.StdEncoding.DecodeString(e.Payload)
	if err != nil {
		return nil, err
	}
	sig, err := base64.StdEncoding.DecodeString(e.Signatures[0].Sig)
	if err != nil || !verifier(k, charge, sig) {
		return nil, fmt.Errorf("signature étrangère")
	}
	return charge, nil
}
