// Package page holds the files the browser of the television loads: the
// page, its stylesheet, its script and the mark of the screen. They are part
// of the binary, so the service needs no directory beside it.
package page

import "embed"

// Files is index.html, app.css, app.js and mark.svg.
//
//go:embed index.html app.css app.js mark.svg
var Files embed.FS
