package main

import (
	"fmt"
	"net"
	"os"
	"strings"
	"time"
)

// Réglages lus dans l'environnement du CronJob (jalon 1c), comme celui de la 08 : toute variable absente rend KO.
func depuisEnv(get func(string) string) (reglages, error) {
	r := reglages{Compte: "/var/run/secrets/kubernetes.io/serviceaccount", Essais: 30, Pause: time.Second}
	var manque []string
	for _, x := range []struct {
		nom string
		v   *string
	}{{"FORGEJO", &r.Forgejo}, {"CA_FORGEJO", &r.CAForgejo}, {"DEPOT", &r.Depot}, {"BRANCHE", &r.Branche},
		{"MODELE", &r.Modele}, {"ESPACE", &r.Espace}, {"PREFIXE", &r.Prefixe}} {
		if *x.v = get(x.nom); *x.v == "" {
			manque = append(manque, x.nom)
		}
	}
	hote, port := get("KUBERNETES_SERVICE_HOST"), get("KUBERNETES_SERVICE_PORT")
	if hote == "" || port == "" {
		manque = append(manque, "KUBERNETES_SERVICE_HOST/PORT")
	}
	if len(manque) > 0 {
		return r, ko("variables absentes : %s", strings.Join(manque, ", "))
	}
	r.API = "https://" + net.JoinHostPort(hote, port)
	return r, nil
}

func main() {
	r, err := depuisEnv(os.Getenv)
	if err == nil {
		err = passage(r, os.Stdout)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "KO   "+err.Error())
		os.Exit(1)
	}
}
