package closure

import (
	"sync"
	"syscall"
)

var coreOnce sync.Once

// limitCoreDumps sets closure's core-dump size limit to 0, inherited by the binaries it runs (cargo dies by signal after a refused
// download under a proxy, CB-M1): a crashed child writes no memory image holding credentials. With a core_pattern that pipes to a
// handler (apport), the kernel still calls the handler, which receives the limit (cadrage-cargo-binaire.md, « limités »).
func limitCoreDumps() {
	coreOnce.Do(func() { _ = syscall.Setrlimit(syscall.RLIMIT_CORE, &syscall.Rlimit{Cur: 0, Max: 0}) })
}
