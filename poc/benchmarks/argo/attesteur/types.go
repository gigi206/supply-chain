// Attesteur de provenance SLSA v1 pour Argo Workflows (banc poc/benchmarks/argo, écrit à sec).
// Bibliothèque standard seule. Les objets de l'API sont lus en types réduits : seuls les champs jugés y figurent.
package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
)

// Refus : motif codé d'un refus d'attester. Tout doute donne un refus, jamais une attestation.
type Refus struct{ Code, Motif string }

func (r *Refus) Error() string { return r.Code + " : " + r.Motif }

func refus(code, f string, a ...any) error { return &Refus{code, fmt.Sprintf(f, a...)} }

type Proprietaire struct {
	APIVersion string `json:"apiVersion"`
	Kind       string `json:"kind"`
	Name       string `json:"name"`
	UID        string `json:"uid"`
	Controller bool   `json:"controller"`
}

type Meta struct {
	Name              string            `json:"name"`
	Namespace         string            `json:"namespace"`
	UID               string            `json:"uid"`
	DeletionTimestamp string            `json:"deletionTimestamp"`
	Labels            map[string]string `json:"labels"`
	Annotations       map[string]string `json:"annotations"`
	OwnerReferences   []Proprietaire    `json:"ownerReferences"`
}

type Workflow struct {
	APIVersion string         `json:"apiVersion"`
	Kind       string         `json:"kind"`
	Metadata   Meta           `json:"metadata"`
	Spec       map[string]any `json:"spec"`
	Status     struct {
		Phase      string         `json:"phase"`
		StartedAt  string         `json:"startedAt"`
		FinishedAt string         `json:"finishedAt"`
		Stocke     map[string]any `json:"storedWorkflowTemplateSpec"`
	} `json:"status"`
}

type Modele struct {
	APIVersion string         `json:"apiVersion"`
	Kind       string         `json:"kind"`
	Metadata   Meta           `json:"metadata"`
	Spec       map[string]any `json:"spec"`
}

type Contexte struct {
	Privileged   *bool `json:"privileged"`
	Capabilities *struct {
		Add []string `json:"add"`
	} `json:"capabilities"`
}

type Montage struct {
	Name      string `json:"name"`
	MountPath string `json:"mountPath"`
	SubPath   string `json:"subPath"`
	ReadOnly  bool   `json:"readOnly"`
}

type Variable struct {
	Name      string         `json:"name"`
	Value     string         `json:"value"`
	ValueFrom map[string]any `json:"valueFrom"`
}

type Conteneur struct {
	Name            string     `json:"name"`
	Image           string     `json:"image"`
	Command         []string   `json:"command"`
	Args            []string   `json:"args"`
	SecurityContext *Contexte  `json:"securityContext"`
	VolumeMounts    []Montage  `json:"volumeMounts"`
	Env             []Variable `json:"env"`
	EnvFrom         []any      `json:"envFrom"`
}

type Termine struct {
	ExitCode int    `json:"exitCode"`
	Reason   string `json:"reason"`
	Message  string `json:"message"`
}

type Statut struct {
	Name         string `json:"name"`
	ImageID      string `json:"imageID"`
	RestartCount int    `json:"restartCount"`
	State        struct {
		Terminated *Termine `json:"terminated"`
	} `json:"state"`
}

type Pod struct {
	APIVersion string `json:"apiVersion"`
	Kind       string `json:"kind"`
	Metadata   Meta   `json:"metadata"`
	Spec       struct {
		ServiceAccountName  string           `json:"serviceAccountName"`
		Automount           *bool            `json:"automountServiceAccountToken"`
		RuntimeClassName    string           `json:"runtimeClassName"`
		NodeName            string           `json:"nodeName"`
		HostNetwork         bool             `json:"hostNetwork"`
		HostPID             bool             `json:"hostPID"`
		HostIPC             bool             `json:"hostIPC"`
		ShareProcess        bool             `json:"shareProcessNamespace"`
		Containers          []Conteneur      `json:"containers"`
		InitContainers      []Conteneur      `json:"initContainers"`
		EphemeralContainers []map[string]any `json:"ephemeralContainers"`
		Volumes             []map[string]any `json:"volumes"`
	} `json:"spec"`
	Status struct {
		Phase             string   `json:"phase"`
		ContainerStatuses []Statut `json:"containerStatuses"`
	} `json:"status"`
}

// canonique : JSON à clés triées, nombres gardés tels quels, sans échappement HTML. Sert au digest des modèles.
func canonique(v any) ([]byte, error) {
	var b bytes.Buffer
	e := json.NewEncoder(&b)
	e.SetEscapeHTML(false)
	if err := e.Encode(v); err != nil {
		return nil, err
	}
	return bytes.TrimSuffix(b.Bytes(), []byte("\n")), nil
}

func sha(b []byte) string { h := sha256.Sum256(b); return hex.EncodeToString(h[:]) }

func digestSpec(spec map[string]any) (string, error) {
	b, err := canonique(spec)
	return sha(b), err
}

// decoder : une seule valeur JSON, nombres gardés en texte.
func decoder(r io.Reader, v any) error {
	d := json.NewDecoder(r)
	d.UseNumber()
	if err := d.Decode(v); err != nil {
		return err
	}
	if _, err := d.Token(); err != io.EOF {
		return fmt.Errorf("données après l'objet JSON")
	}
	return nil
}
