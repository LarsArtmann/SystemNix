package page

import (
	"io/fs"
	"regexp"
	"strings"
	"testing"
)

func text(t *testing.T, name string) string {
	t.Helper()
	raw, err := fs.ReadFile(Files, name)
	if err != nil {
		t.Fatalf("the package has no %s: %v", name, err)
	}
	return string(raw)
}

// The formatter of the repository shapes the three files its own way: a long
// tag or call is wrapped one argument a line, strings are in double quotes
// and a wrapped call ends with a comma (on 2026-12-25 a format run over the
// tree laid the script out so, and every string of these tests missed). A test
// reads a file in a normal form and judges what it says, not how it lies:
// squeezed keeps one space for a run of whitespace (the page and the
// stylesheet), flat keeps no whitespace and makes every quote a single one
// (the script). A wanted text of the script is written flat and without the
// closing bracket of a call, which the formatter may have moved.
func squeezed(source string) string {
	return whitespace.ReplaceAllString(source, " ")
}

func flat(source string) string {
	return strings.NewReplacer(`"`, "'", " ", "", "\t", "", "\n", "", "\r", "").Replace(source)
}

func pageText(t *testing.T) string {
	t.Helper()
	return squeezed(text(t, "index.html"))
}

func scriptText(t *testing.T) string {
	t.Helper()
	return flat(text(t, "app.js"))
}

func stylesheetText(t *testing.T) string {
	t.Helper()
	return squeezed(text(t, "app.css"))
}

// excerpt is the start of what follows a text in a source, for a message.
func excerpt(source, after string) string {
	at := strings.Index(source, after)
	if at < 0 {
		return "(no " + after + ")"
	}
	return source[at:min(len(source), at+80)]
}

func TestThePageNamesItsFilesAsTheServerServesThem(t *testing.T) {
	for _, name := range []string{"index.html", "app.css", "app.js", "mark.svg"} {
		if _, err := fs.Stat(Files, name); err != nil {
			t.Errorf("the package has no %s: %v", name, err)
		}
	}
	page := pageText(t)
	for _, wanted := range []string{
		`<html lang="en">`, `<meta name="viewport"`, `<meta name="color-scheme" content="dark"`,
		`href="/static/app.css"`, `src="/static/app.js"`, `href="/static/font.ttf"`, `href="/static/mark.svg"`, `rel="icon"`,
		`<main class="screen">`, `<noscript`,
	} {
		if !strings.Contains(page, wanted) {
			t.Errorf("the page has no %s", wanted)
		}
	}
	// The browser of a television is old: nothing of the page needs a module
	// script, and the script asks for nothing modern.
	for _, modern := range []string{` type="module"`, "importmap", `<script type="importmap"`} {
		if strings.Contains(page, modern) {
			t.Errorf("the page uses %s", modern)
		}
	}
}

var (
	whitespace  = regexp.MustCompile(`\s+`)
	idInPage    = regexp.MustCompile(` id="([^"]+)"`)
	idAsked     = regexp.MustCompile(`\b(?:byId|put)\('([^']+)'`)
	idMade      = regexp.MustCompile(`\.id='([^']+)'`)
	keptClass   = regexp.MustCompile(`kept\([^,]+,[^,]+,'[a-z0-9]+','([a-z][a-z-]*)'`)
	madeClass   = regexp.MustCompile(`make\('[a-z]+','([a-z][a-z-]*)'`)
	addedClass  = regexp.MustCompile(`classList\.(?:add|toggle|remove|contains)\('([a-z][a-z-]*)'`)
	classInPage = regexp.MustCompile(`class="([^"]+)"`)
	cssClass    = regexp.MustCompile(`\.[a-z][a-z0-9-]*`)
	cssComment  = regexp.MustCompile(`(?s)/\*.*?\*/`)
)

func classes(text string) map[string]bool {
	found := map[string]bool{}
	for _, expression := range []*regexp.Regexp{keptClass, madeClass, addedClass} {
		for _, match := range expression.FindAllStringSubmatch(text, -1) {
			for name := range strings.FieldsSeq(match[1]) {
				found[name] = true
			}
		}
	}
	for _, match := range classInPage.FindAllStringSubmatch(text, -1) {
		for name := range strings.FieldsSeq(match[1]) {
			found[name] = true
		}
	}
	return found
}

func styledClasses(stylesheet string) map[string]bool {
	found := map[string]bool{}
	withoutComments := cssComment.ReplaceAllString(stylesheet, "")
	for _, at := range cssClass.FindAllStringIndex(withoutComments, -1) {
		// The dot of a file name ("font.ttf") names no class.
		if at[0] > 0 && isLetter(withoutComments[at[0]-1]) && at[1] < len(withoutComments) && withoutComments[at[1]] == '"' {
			continue
		}
		found[strings.TrimPrefix(withoutComments[at[0]:at[1]], ".")] = true
	}
	return found
}

func isLetter(character byte) bool {
	return character >= 'a' && character <= 'z' || character >= 'A' && character <= 'Z'
}

func TestEveryElementTheScriptAsksForIsInThePageOrMadeByIt(t *testing.T) {
	page, script := pageText(t), scriptText(t)
	have := map[string]bool{}
	for _, match := range idInPage.FindAllStringSubmatch(page, -1) {
		have[match[1]] = true
	}
	for _, match := range idMade.FindAllStringSubmatch(script, -1) {
		have[match[1]] = true
	}
	if len(have) == 0 {
		t.Fatalf("no id was found in the page")
	}
	for _, match := range idAsked.FindAllStringSubmatch(script, -1) {
		if !have[match[1]] {
			t.Errorf("the script asks for #%s, which neither the page has nor the script makes", match[1])
		}
	}
	for id := range have {
		if !regexp.MustCompile(`'` + regexp.QuoteMeta(id) + `'`).MatchString(script) {
			t.Errorf("#%s is in the page and the script never names it", id)
		}
	}
}

func TestEveryClassIsStyledAndEveryStyleIsUsed(t *testing.T) {
	page, script, stylesheet := pageText(t), scriptText(t), text(t, "app.css")
	used := classes(page)
	for name := range classes(script) {
		used[name] = true
	}
	styled := styledClasses(stylesheet)
	if len(used) == 0 || len(styled) == 0 {
		t.Fatalf("classes used %d, styled %d", len(used), len(styled))
	}
	for name := range used {
		if !styled[name] {
			t.Errorf("the class %s is used and has no rule", name)
		}
	}
	for name := range styled {
		if !used[name] {
			t.Errorf("the rule for .%s styles nothing", name)
		}
	}
}

func TestTheScreenNeverScrollsAtTelevisionSizes(t *testing.T) {
	stylesheet := text(t, "app.css")
	for _, wanted := range []string{
		// The screen is the viewport, cut rather than scrolled.
		"height: 100vh;", "overflow: hidden;", "grid-template-rows: minmax(0, 1fr) auto auto;",
		// ...until a window is too narrow for one screen, then it may scroll.
		"@media (max-width: 64rem)", "overflow: auto;", "height: auto;",
		// The days of the forecast share one row.
		"grid-template-columns: repeat(4, minmax(0, 1fr));",
		// Nothing moves for someone who asked for less motion.
		"@media (prefers-reduced-motion: reduce)",
	} {
		if !strings.Contains(stylesheet, wanted) {
			t.Errorf("the stylesheet has no %s", wanted)
		}
	}
	// A size that does not follow the screen's height or width would break
	// the budget of the screen on another television.
	pixel := regexp.MustCompile(`[0-9.]+px`)
	for line := range strings.SplitSeq(stylesheet, "\n") {
		if strings.Contains(line, "border") || strings.Contains(line, "1px") {
			continue
		}
		if pixel.MatchString(line) {
			t.Errorf("a size in pixels: %s", strings.TrimSpace(line))
		}
	}
}

// The browser of the television is Chrome 87 (webOS 6.5.3), and nothing loads
// the page on an engine that old but the set. The lists name interfaces of
// the script and features of the stylesheet that came after that engine: a
// line that uses one fails the build instead of the screen. They are a floor,
// not a proof that the page works on the set; what the set showed is written
// in its runbook.
func TestThePageNeedsNothingNewerThanTheSet(t *testing.T) {
	script := text(t, "app.js") + text(t, "index.html")
	for _, newer := range []struct{ what, token string }{
		{"Array.prototype.at", ".at("},
		{"Object.hasOwn", "Object.hasOwn"},
		{"structuredClone", "structuredClone"},
		{"findLast and findLastIndex", "findLast"},
		{"crypto.randomUUID", "randomUUID"},
		{"AbortSignal.timeout", "AbortSignal.timeout"},
		{"AbortSignal.any", "AbortSignal.any"},
		{"toSorted, toReversed and toSpliced", ".toSorted("},
		{"Object.groupBy and Map.groupBy", ".groupBy("},
		{"Promise.withResolvers", "Promise.withResolvers"},
		{"Promise.try", "Promise.try"},
		{"Array.fromAsync", "fromAsync"},
		{"URL.canParse and URL.parse", "URL.canParse"},
		{"RegExp.escape", "RegExp.escape"},
		{"the popover of an element", "showPopover"},
		{"the scrollend event", "scrollend"},
		{"an element that is inert", " inert"},
	} {
		if strings.Contains(script, newer.token) {
			t.Errorf("the page uses %s (%s), and the browser of the set does not have it", newer.what, newer.token)
		}
	}

	stylesheet := text(t, "app.css")
	for _, newer := range []struct{ what, token string }{
		{"the selector :has()", ":has("},
		{"the selectors :is() and :where()", ":is("},
		{"the selectors :is() and :where()", ":where("},
		{"aspect-ratio", "aspect-ratio"},
		{"a container query", "@container"},
		{"a container query", "container-type"},
		{"a cascade layer", "@layer"},
		{"the units of the small and the large viewport", "dvh"},
		{"the units of the small and the large viewport", "svh"},
		{"the units of the small and the large viewport", "lvh"},
		{"color-mix()", "color-mix("},
		{"oklch()", "oklch("},
		{"oklab()", "oklab("},
		{"a scope", "@scope"},
		{"text-wrap", "text-wrap"},
		{"subgrid", "subgrid"},
		{"scrollbar-gutter", "scrollbar-gutter"},
		{"scrollbar-width", "scrollbar-width"},
		{"scrollbar-color", "scrollbar-color"},
		{"accent-color", "accent-color"},
		{"the rotate property", "rotate:"},
		{"the scale property", "scale:"},
		{"the translate property", "translate:"},
		{"light-dark()", "light-dark("},
		{"a starting style", "@starting-style"},
		{"field-sizing", "field-sizing"},
		{"an anchor", "anchor-name"},
		{"shape()", "shape("},
		{"text-box-trim", "text-box"},
	} {
		if strings.Contains(stylesheet, newer.token) {
			t.Errorf("the stylesheet uses %s (%s), and the browser of the set does not have it", newer.what, newer.token)
		}
	}
}

// The block about the AI agents answers at a glance (a figure beside its
// name), its lines are dense, and the line of an allowance carries a thin
// bar and what comes first. The page also names a ledger it could not
// place: the browser puts what does not fit into a third column beyond the
// screen, where nobody would see it. These strings name what the script and
// the stylesheet must hold; what the set shows is in its runbook.
func TestThePagePlacesTheHeadlineTheBarAndTheColourOfALine(t *testing.T) {
	script, stylesheet := scriptText(t), stylesheetText(t)
	for _, wanted := range []string{
		"if(group.headline)", "'span','headline'", "'span','headline-value'",
		"setTone(headline,group.headline.tone)", "classList.add('has-headline'",
		"reading.used!==undefined", "classList.add('has-quota'",
		"row.style.setProperty('--used',reading.used+'%'", "'dd','note'", "setTone(row,reading.tone)",
		"classList.toggle('tone-accent',tone==='accent'",
		"classList.toggle('tone-success',tone==='success'",
		"classList.toggle('tone-warning',tone==='warning'",
		"classList.toggle('tone-danger',tone==='danger'",
	} {
		if !strings.Contains(script, wanted) {
			t.Errorf("the script has no %s", wanted)
		}
	}
	for _, wanted := range []string{
		".group-title", ".headline", ".headline-value",
		".tone-accent .headline-value", ".tone-success .value", ".tone-warning .value", ".tone-danger .value",
		".has-headline .reading", ".has-headline dt", "text-overflow: ellipsis;",
		".reading.has-quota", "var(--used, 0%)", ".note:empty",
	} {
		if !strings.Contains(stylesheet, wanted) {
			t.Errorf("the stylesheet has no %s", wanted)
		}
	}
}

func TestThePageNamesALedgerItCouldNotPlace(t *testing.T) {
	page, script, stylesheet := pageText(t), scriptText(t), stylesheetText(t)
	for _, wanted := range []string{`<p class="cut" id="cut" role="status"></p>`} {
		if !strings.Contains(page, wanted) {
			t.Errorf("the page has no %s", wanted)
		}
	}
	for _, wanted := range []string{"ledger.scrollWidth>ledger.clientWidth+1", "put('cut',", "reportTheCut();", "document.fonts.ready"} {
		if !strings.Contains(script, wanted) {
			t.Errorf("the script has no %s", wanted)
		}
	}
	if !strings.Contains(stylesheet, ".cut") {
		t.Errorf("the stylesheet has no .cut")
	}
}

// The script hides the buttons of a media player that is gone by setting
// hidden. The rule that shows them as a flex row outranks the browser's own
// rule for a hidden element, so the stylesheet has to hide them itself.
// A page stays open on the set for days, through deploys: the files it was
// loaded from are then older than the ones the service serves. The page
// carries its version, which the service fills in, and loads itself again
// when its stream comes back and the version served moved.
func TestThePageLoadsItselfAgainAfterADeploy(t *testing.T) {
	page, script := pageText(t), scriptText(t)
	if wanted := `<meta name="page-version" content=""`; !strings.Contains(page, wanted) {
		t.Errorf("the page has no %s", wanted)
	}
	for _, wanted := range []string{
		"fetch('/page-version',{cache:'no-store'})", `meta[name='page-version']`, "location.reload();",
		"served!==own.content", "put('notice','');followADeploy();",
		"stream.readyState===EventSource.CLOSED", "if(source===stream){source=listen();}",
		"source.readyState!==EventSource.OPEN?now-streamBegan>15000:now-lastSnapshot>120000",
		"source.close();source=listen();",
	} {
		if !strings.Contains(script, wanted) {
			t.Errorf("the script has no %s", wanted)
		}
	}
	if version := Version(); len(version) != 12 || strings.Trim(version, "0123456789abcdef") != "" {
		t.Errorf("the version of the page is %q", version)
	}
}

func TestAPlayerThatIsGoneTakesItsButtonsOffTheScreen(t *testing.T) {
	script, stylesheet := scriptText(t), stylesheetText(t)
	for _, wanted := range []string{"media.hidden=true;", ".media[hidden]", "display: none;"} {
		if !strings.Contains(script, wanted) && !strings.Contains(stylesheet, wanted) {
			t.Errorf("neither the script nor the stylesheet has %s", wanted)
		}
	}
	if !strings.Contains(stylesheet, ".media[hidden] { display: none; }") {
		t.Errorf("the stylesheet does not hide a hidden media block; it has:\n%s", excerpt(stylesheet, ".media[hidden]"))
	}
}
