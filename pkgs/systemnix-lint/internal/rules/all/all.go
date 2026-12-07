// Package all registers every rule of the binary. Import it for its side
// effects only: the command imports this one package, so adding a rule is
// one line here instead of an edit to the command's import list, and a
// test that wants the real registry imports the same package the command
// does.
package all

import (
	_ "github.com/larsartmann/systemnix/systemnix-lint/internal/rules/doclinks"
	_ "github.com/larsartmann/systemnix/systemnix-lint/internal/rules/pinrow"
	_ "github.com/larsartmann/systemnix/systemnix-lint/internal/rules/todobulk"
)
