# Chaîne Go qui compile closure (sourcée par les bancs) : Go 1.27.5, tâche mise outils:go-1.27.5, vérifiée par sum.golang.org. go.mod exige
# go 1.27 : la chaîne 1.24.7 de mise refuse le module (cadrage-modernisation.md) ; elle ne construit plus que sample-app.
GO_CLOSURE=${GO_OUTIL:-$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.5.linux-amd64/bin/go}
export GOTOOLCHAIN=local
