// Package page holds the files the browser of the television loads: the
// page, its stylesheet, its script and the mark of the screen. They are part
// of the binary, so the service needs no directory beside it.
package page

import (
	"crypto/sha256"
	"embed"
	"encoding/hex"
)

// Files is index.html, app.css, app.js and mark.svg.
//
//go:embed index.html app.css app.js mark.svg
var Files embed.FS

// Version names the three files the page is made of: the first twelve hex
// digits of their sum. A page that stays open for days compares it with the
// version the service serves when its stream comes back, and loads itself
// again when the service was deployed with other files meanwhile.
func Version() string {
	sum := sha256.New()
	for _, name := range []string{"index.html", "app.css", "app.js"} {
		content, _ := Files.ReadFile(name)
		sum.Write(content)
	}
	return hex.EncodeToString(sum.Sum(nil))[:12]
}
