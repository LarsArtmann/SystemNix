package view

import (
	"encoding/json/v2"
	"strings"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
)

// agents is the block about the AI agents as a layout names it: two agents,
// a provider with three windows, a local brain without a plan and one more
// provider whose plan reports nothing.
var agents = layout.AI{
	Name:   "Agents",
	Busy:   "In flight",
	Agents: []string{"crush", "crush-broadwell"},
	Providers: []layout.Provider{
		{Upstream: "zai", Label: "Z.ai", Quota: "zai", Windows: []string{"5-hour burst", "Weekly credits", "Monthly tools"}},
		{Upstream: "llama-chat", Label: "Local brain"},
		{Upstream: "kimi", Label: "Kimi", Quota: "kimi"},
	},
}

func call(client, upstream, stage string) aimeter.Call {
	return aimeter.Call{Client: client, Upstream: upstream, Stage: stage}
}

// at is a moment of the day of the tests.
func at(hour, minute int) time.Time {
	return time.Date(now.Year(), now.Month(), now.Day(), hour, minute, 0, 0, home)
}

// table is the meter's live table on a busy evening: three agents at
// z.ai, two of them being answered; one document service that is not an
// agent; agents at an upstream the block does not name and one not routed
// yet; two at the local brain, whose gate is closed for a spent quota.
var table = aimeter.Live{
	Calls: []aimeter.Call{
		call("crush", "zai", aimeter.StageStreaming),
		call("crush", "zai", aimeter.StageSent),
		call("crush-broadwell", "zai", aimeter.StageQueued),
		call("paperless-gpt", "zai", aimeter.StageStreaming),
		call("crush", "gemini", aimeter.StageSent),
		call("crush", "", aimeter.StageReadingBody),
		call("crush-broadwell", "llama-chat", aimeter.StageRetrying),
		call("crush", "llama-chat", "a stage nobody here knows"),
		call("crush-pool", "zai", aimeter.StageSent),
	},
	Upstreams: []aimeter.Upstream{
		{Name: "zai", Gate: &aimeter.Gate{Waiting: 1, Inflight: 2, Limit: 6}},
		{Name: "gemini"},
		{Name: "llama-chat", Gate: &aimeter.Gate{Limit: 4, QuotaExhausted: true, QuotaResetAt: at(18, 58)}},
	},
}

func share(percent float64) *float64 { return &percent }

// quotas is what the quota board last answered with numbers for the plans
// of the block: the burst of z.ai half used and about to run dry, its
// weekly pool nearly gone and coming back in slices.
var quotas = map[string][]quotaboard.Window{
	"zai": {
		{Label: "5-hour burst", UsedPercent: 55, Tone: "success", ResetsAt: at(20, 58), ResetKind: quotaboard.ResetFull, ProjectedExhaustAt: at(18, 30)},
		{Label: "Weekly credits", UsedPercent: 98.48570217142857, Tone: "danger", ResetsAt: at(18, 17), ResetKind: quotaboard.ResetRefill, RefillPercent: share(2)},
	},
}

func TestBuildPutsTheAgentsLastInTheLedger(t *testing.T) {
	screenWithAgents := screen
	screenWithAgents.AI = &agents
	before := len(Build(Source{Layout: screen, States: states, Now: now}).Groups)
	model := Build(Source{Layout: screenWithAgents, States: states, Zone: home, Now: now, Live: &table, Quotas: quotas})
	if len(model.Groups) != before+1 {
		t.Fatalf("groups: %d, wanted the %d of the screen and the agents", len(model.Groups), before)
	}
	shown := model.Groups[len(model.Groups)-1]
	if shown.Name != "Agents" || len(shown.Readings) != 7 {
		t.Fatalf("the block: %+v", shown)
	}
	// Every call of an agent counts, at whichever upstream and routed or
	// not; the document service does not.
	if got := shown.Readings[0]; got != (Reading{Label: "In flight", Value: "7", Tone: ToneAccent}) {
		t.Errorf("the agents in flight: %+v", got)
	}
	if got := shown.Readings[1]; got != (Reading{Label: "Z.ai", Value: "2 running · 1 waiting", Tone: ToneAccent}) {
		t.Errorf("z.ai: %+v", got)
	}
	burst := shown.Readings[2]
	if burst.Label != "5-hour burst" || burst.Value != "55" || burst.Unit != "%" || burst.Tone != ToneSuccess || burst.Used == nil || *burst.Used != 55 {
		t.Errorf("the burst: %+v", burst)
	}
	if burst.Note != "runs dry 18:30 · resets 20:58" {
		t.Errorf("what is still to come for the burst: %q", burst.Note)
	}
	weekly := shown.Readings[3]
	if weekly.Value != "98.5" || weekly.Tone != ToneDanger || weekly.Used == nil || *weekly.Used > 98.49 || *weekly.Used < 98.48 {
		t.Errorf("the weekly pool: %+v", weekly)
	}
	if weekly.Note != "refills 18:17" {
		t.Errorf("what is still to come for the pool: %q", weekly.Note)
	}
	// A window the plan does not report has no figure, and no bar.
	if got := shown.Readings[4]; got != (Reading{Label: "Monthly tools", Value: Missing}) {
		t.Errorf("a window without numbers: %+v", got)
	}
	// The gate of the local brain is closed: the waiting calls get no slot
	// until the window returns, whatever they do.
	if got := shown.Readings[5]; got != (Reading{Label: "Local brain", Value: "2 waiting", Tone: ToneDanger, Note: "quota spent until 18:58"}) {
		t.Errorf("the local brain: %+v", got)
	}
	if got := shown.Readings[6]; got != (Reading{Label: "Kimi", Value: "idle"}) {
		t.Errorf("a provider without calls: %+v", got)
	}
}

func TestTheAgentBlockHasItsShapeBeforeTheMeterAnswered(t *testing.T) {
	screenWithAgents := screen
	screenWithAgents.AI = &agents
	shown := Build(Source{Layout: screenWithAgents, States: states, Now: now, Quotas: quotas}).Groups[1]
	if shown.Name != "Agents" || len(shown.Readings) != 7 {
		t.Fatalf("the shape of the block: %+v", shown)
	}
	for index, label := range []string{"In flight", "Z.ai", "5-hour burst", "Weekly credits", "Monthly tools", "Local brain", "Kimi"} {
		if got := shown.Readings[index]; got != (Reading{Label: label, Value: Missing}) {
			t.Errorf("line %d: %+v", index+1, got)
		}
	}
}

func TestAScreenWithoutTheAgentBlockHasNoLineOfAgents(t *testing.T) {
	plain := Build(Source{Layout: screen, States: states, Now: now, Live: &table, Quotas: quotas})
	withBlock := Build(Source{Layout: screen, States: states, Now: now})
	if len(plain.Groups) != len(withBlock.Groups) {
		t.Errorf("a table of the meter made a block the layout does not have: %d against %d", len(plain.Groups), len(withBlock.Groups))
	}
}

func TestABlockWithoutWordsOfItsOwnHasTheUsualOnes(t *testing.T) {
	plain := agents
	plain.Name, plain.Busy = "", ""
	shown := buildAgents(plain, &table, quotas, home, now)
	if shown.Name != "AI agents" || shown.Readings[0].Label != "Busy now" {
		t.Errorf("the words of the block: %q, %q", shown.Name, shown.Readings[0].Label)
	}
}

func TestAProviderIsCountedByTheCallsOfAgentsOnly(t *testing.T) {
	cases := []struct {
		name  string
		calls []aimeter.Call
		want  string
	}{
		{"nothing", nil, "idle"},
		{"one running", []aimeter.Call{call("crush", "zai", aimeter.StageReceiving)}, "1 running"},
		{"one waiting", []aimeter.Call{call("crush", "zai", aimeter.StageQueued)}, "1 waiting"},
		{"arriving", []aimeter.Call{call("crush", "zai", aimeter.StageReadingBody)}, "1 waiting"},
		{"between two attempts", []aimeter.Call{call("crush", "zai", aimeter.StageRetrying)}, "1 waiting"},
		{"both", []aimeter.Call{call("crush", "zai", aimeter.StageStreaming), call("crush", "zai", aimeter.StageQueued)}, "1 running · 1 waiting"},
		{"another client at the same upstream", []aimeter.Call{call("paperless-gpt", "zai", aimeter.StageStreaming)}, "idle"},
		{"another upstream", []aimeter.Call{call("crush", "kimi", aimeter.StageSent)}, "idle"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			live := aimeter.Live{Calls: testCase.calls}
			if got := providerReading(agents.Providers[0], agentLoads(agents, live)[1]["zai"], live, home, now); got != (Reading{Label: "Z.ai", Value: testCase.want}) && got.Tone == ToneAccent && testCase.want == "idle" {
				t.Errorf("got %+v", got)
			} else if got.Value != testCase.want || got.Tone != map[bool]string{true: ToneAccent, false: ""}[testCase.want != "idle"] {
				t.Errorf("got %+v, wanted %q", got, testCase.want)
			}
		})
	}
}

func TestASpentQuotaIsSaidUntilWhenItReturns(t *testing.T) {
	cases := []struct {
		name string
		gate *aimeter.Gate
		want string
	}{
		{"a gate that is open", &aimeter.Gate{Limit: 6}, ""},
		{"an upstream without a gate", nil, ""},
		{"spent, with the moment it returns", &aimeter.Gate{QuotaExhausted: true, QuotaResetAt: at(18, 58)}, "quota spent until 18:58"},
		{"spent, tomorrow", &aimeter.Gate{QuotaExhausted: true, QuotaResetAt: at(18, 58).AddDate(0, 0, 1)}, "quota spent until Sun 18:58"},
		{"spent, the moment it returns not named", &aimeter.Gate{QuotaExhausted: true}, "quota spent"},
		{"spent, the moment it returns has passed", &aimeter.Gate{QuotaExhausted: true, QuotaResetAt: at(17, 0)}, "quota spent"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			live := aimeter.Live{Upstreams: []aimeter.Upstream{{Name: "zai", Gate: testCase.gate}}}
			got := providerReading(agents.Providers[0], load{}, live, home, now)
			wantTone := ""
			if testCase.want != "" {
				wantTone = ToneDanger
			}
			if got.Value != "idle" || got.Note != testCase.want || got.Tone != wantTone {
				t.Errorf("got %+v, wanted the note %q", got, testCase.want)
			}
		})
	}
	// An upstream the meter does not list has no gate to read.
	live := aimeter.Live{}
	if got := providerReading(agents.Providers[2], load{}, live, home, now); got.Note != "" || got.Tone != "" {
		t.Errorf("an upstream the meter does not know: %+v", got)
	}
}

func TestANoteNamesOnlyWhatIsStillToCome(t *testing.T) {
	cases := []struct {
		name   string
		window quotaboard.Window
		want   string
	}{
		{"nothing to come", quotaboard.Window{Label: "Weekly credits", UsedPercent: 10, Tone: "success"}, ""},
		{"a reset today", quotaboard.Window{ResetsAt: at(20, 58), ResetKind: quotaboard.ResetFull}, "resets 20:58"},
		{"a reset that has passed", quotaboard.Window{ResetsAt: at(17, 58), ResetKind: quotaboard.ResetFull}, ""},
		{"a refill", quotaboard.Window{ResetsAt: at(18, 17), ResetKind: quotaboard.ResetRefill, RefillPercent: share(2)}, "refills 18:17"},
		{"a reset tomorrow", quotaboard.Window{ResetsAt: at(18, 58).AddDate(0, 0, 1), ResetKind: quotaboard.ResetFull}, "resets Sun 18:58"},
		{"a reset in a month", quotaboard.Window{ResetsAt: at(18, 58).AddDate(0, 0, 30), ResetKind: quotaboard.ResetFull}, "resets 18 Jan 18:58"},
		{"running dry", quotaboard.Window{ProjectedExhaustAt: at(18, 30)}, "runs dry 18:30"},
		{"running dry and coming back", quotaboard.Window{ProjectedExhaustAt: at(18, 30), ResetsAt: at(20, 58), ResetKind: quotaboard.ResetFull}, "runs dry 18:30 · resets 20:58"},
		{"dry already", quotaboard.Window{ProjectedExhaustAt: at(18, 10), ResetsAt: at(20, 58), ResetKind: quotaboard.ResetFull}, "resets 20:58"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			windows := map[string][]quotaboard.Window{"zai": {testCase.window}}
			got := quotaReading("Weekly credits", windows["zai"], home, now)
			if got.Note != testCase.want {
				t.Errorf("got %q, wanted %q", got.Note, testCase.want)
			}
		})
	}
}

func TestAWindowIsShownWithinTheBarAndInTheToneOfTheBoard(t *testing.T) {
	cases := []struct {
		name  string
		window quotaboard.Window
		value string
		used  float64
		tone  string
	}{
		{"a figure with spare decimals", quotaboard.Window{Label: "Weekly credits", UsedPercent: 98.48570217142857, Tone: "danger"}, "98.5", 98.48570217142857, ToneDanger},
		{"a whole figure", quotaboard.Window{Label: "Weekly credits", UsedPercent: 55, Tone: "warning"}, "55", 55, ToneWarning},
		{"nothing used", quotaboard.Window{Label: "Weekly credits", UsedPercent: 0, Tone: "success"}, "0", 0, ToneSuccess},
		{"more than the bar holds", quotaboard.Window{Label: "Weekly credits", UsedPercent: 140, Tone: "danger"}, "100", 100, ToneDanger},
		{"a figure below nothing", quotaboard.Window{Label: "Weekly credits", UsedPercent: -5, Tone: "success"}, "0", 0, ToneSuccess},
		{"a tone the board added later", quotaboard.Window{Label: "Weekly credits", UsedPercent: 40, Tone: "calm"}, "40", 40, ""},
		{"no tone at all", quotaboard.Window{Label: "Weekly credits", UsedPercent: 40}, "40", 40, ""},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			got := quotaReading("Weekly credits", []quotaboard.Window{testCase.window}, home, now)
			if got.Value != testCase.value || got.Unit != "%" || got.Tone != testCase.tone || got.Used == nil || *got.Used != testCase.used {
				t.Errorf("got %+v, wanted %q %% used %v in %q", got, testCase.value, testCase.used, testCase.tone)
			}
		})
	}
}

func TestAWindowNobodyReportedHasNoBar(t *testing.T) {
	for name, windows := range map[string][]quotaboard.Window{"no plan": nil, "a plan without windows": {}, "a plan with other windows": {{Label: "Weekly credits", UsedPercent: 40}}} {
		got := quotaReading("5-hour burst", windows, home, now)
		if got != (Reading{Label: "5-hour burst", Value: Missing}) {
			t.Errorf("%s: %+v", name, got)
		}
	}
}

func TestAFigureTravelsWithItsToneItsBarAndItsNoteOrWithNoneOfThem(t *testing.T) {
	figure := Group{Name: "A", Readings: []Reading{
		{Label: "Power", Value: "22.14", Unit: "W"},
		{Label: "Z.ai", Value: "62 waiting", Tone: ToneDanger, Note: "quota spent until 18:58"},
		{Label: "Weekly credits", Value: "98.5", Unit: "%", Used: share(98.5), Tone: ToneDanger, Note: "refills 18:17"},
	}}
	raw, err := json.Marshal(figure)
	if err != nil {
		t.Fatalf("marshalling: %v", err)
	}
	want := `{"name":"A","readings":[{"label":"Power","value":"22.14","unit":"W"},{"label":"Z.ai","value":"62 waiting","tone":"danger","note":"quota spent until 18:58"},` +
		`{"label":"Weekly credits","value":"98.5","unit":"%","tone":"danger","used":98.5,"note":"refills 18:17"}]}`
	if string(raw) != want {
		t.Errorf("on the wire:\n%s\nwanted:\n%s", raw, want)
	}
	for _, absent := range []string{`"tone"`, `"used"`, `"note"`} {
		if strings.Contains(strings.SplitN(string(raw), `{"label":"Z.ai"`, 2)[0], absent) {
			t.Errorf("a figure of Home Assistant carries %s", absent)
		}
	}
}
