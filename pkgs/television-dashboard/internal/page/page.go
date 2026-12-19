// Package page holds the three files the browser of the television loads:
// the page, its stylesheet and its script. They are part of the binary, so
// the service needs no directory beside it.
package page

import "embed"

// Files is index.html, app.css and app.js.
//
//go:embed index.html app.css app.js
var Files embed.FS
