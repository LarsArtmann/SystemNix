package layout

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeLayout(t *testing.T, text string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "layout.json")
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatalf("writing the layout: %v", err)
	}
	return path
}

const goodLayout = `{
  "title": "Home",
  "weather": true,
  "groups": [
    {"name": "The desk", "readings": [{"entity": "sensor.power", "label": "Power now"}, {"entity": "sensor.cost"}]}
  ],
  "toggles": [{"entity": "switch.monitor", "label": "Monitor"}],
  "scripts": [{"entity": "script.sleep_now"}],
  "announce": {"script": "script.announce", "label": "Say it"},
  "mediaPlayer": "media_player.television"
}`

func TestLoadReadsTheLayout(t *testing.T) {
	file, err := Load(writeLayout(t, goodLayout))
	if err != nil {
		t.Fatalf("a good layout is refused: %v", err)
	}
	if file.Title != "Home" || !file.Weather {
		t.Errorf("title and weather: %q, %t", file.Title, file.Weather)
	}
	if len(file.Groups) != 1 || file.Groups[0].Name != "The desk" || len(file.Groups[0].Readings) != 2 {
		t.Fatalf("the groups did not arrive: %+v", file.Groups)
	}
	if file.Groups[0].Readings[1].Label != "" {
		t.Errorf("a reading without a label got one: %q", file.Groups[0].Readings[1].Label)
	}
	if len(file.Toggles) != 1 || file.Toggles[0].Entity != "switch.monitor" || file.Toggles[0].Label != "Monitor" {
		t.Errorf("the toggles: %+v", file.Toggles)
	}
	if len(file.Scripts) != 1 || file.Scripts[0].Entity != "script.sleep_now" {
		t.Errorf("the scripts: %+v", file.Scripts)
	}
	if file.Announce == nil || file.Announce.Script != "script.announce" || file.Announce.Label != "Say it" {
		t.Errorf("the announcement: %+v", file.Announce)
	}
	if file.MediaPlayer != "media_player.television" {
		t.Errorf("the media player: %q", file.MediaPlayer)
	}
}

func TestLoadNamesWhatItCannotRead(t *testing.T) {
	_, missing := Load(filepath.Join(t.TempDir(), "nowhere.json"))
	if missing == nil || !strings.Contains(missing.Error(), "layout: ") {
		t.Errorf("a missing file: %v", missing)
	}
	_, broken := Load(writeLayout(t, `{"title": `))
	if broken == nil || !strings.Contains(broken.Error(), "is not a layout file") {
		t.Errorf("a broken file: %v", broken)
	}
	_, refused := Load(writeLayout(t, `{"groups": [{"readings": [{"entity": "sensor.a"}]}]}`))
	if refused == nil || !strings.Contains(refused.Error(), "group 1 has no name") {
		t.Errorf("a refused file: %v", refused)
	}
}

func TestValidateRefusesWhatTheScreenCannotShow(t *testing.T) {
	cases := []struct {
		name string
		text string
		want string
	}{
		{"nothing at all", `{}`, "nothing to show"},
		{"an entity that is not one", `{"groups": [{"name": "A", "readings": [{"entity": "Power"}]}]}`, `"Power" is not an entity id`},
		{"an entity with a space", `{"toggles": [{"entity": "switch.my switch"}]}`, "is not an entity id"},
		{"the same entity twice in a group", `{"groups": [{"name": "A", "readings": [{"entity": "sensor.a"}, {"entity": "sensor.a"}]}]}`, "sensor.a is named twice, as reading and as reading"},
		{"a toggle that is also a reading", `{"groups": [{"name": "A", "readings": [{"entity": "switch.a"}]}], "toggles": [{"entity": "switch.a"}]}`, "named twice, as reading and as toggle"},
		{"a group without a name", `{"groups": [{"readings": [{"entity": "sensor.a"}]}]}`, "group 1 has no name"},
		{"a group without readings", `{"groups": [{"name": "A"}]}`, `"A" has no reading`},
		{"a script that is no script", `{"scripts": [{"entity": "sensor.a"}]}`, "sensor.a is not a script"},
		{"an announcement that is no script", `{"scripts": [{"entity": "script.b"}], "announce": {"script": "switch.a"}}`, "announce: switch.a is not a script"},
		{"a script that is both", `{"scripts": [{"entity": "script.a"}], "announce": {"script": "script.a"}}`, "script.a is both a button and the announcement"},
		{"a media player that is none", `{"scripts": [{"entity": "script.a"}], "mediaPlayer": "switch.a"}`, "switch.a is not a media player"},
		{"a media player without a domain", `{"scripts": [{"entity": "script.a"}], "mediaPlayer": "television"}`, "television is not a media player"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			_, err := Load(writeLayout(t, testCase.text))
			if err == nil || !strings.Contains(err.Error(), testCase.want) {
				t.Fatalf("wanted an error with %q, got %v", testCase.want, err)
			}
		})
	}
}

func TestValidateTakesAnEmptyOptionalPart(t *testing.T) {
	file, err := Load(writeLayout(t, `{"title": "Home", "groups": [{"name": "A", "readings": [{"entity": "sensor.a"}]}]}`))
	if err != nil {
		t.Fatalf("refused: %v", err)
	}
	if file.Announce != nil || file.MediaPlayer != "" || len(file.Toggles) != 0 || len(file.Scripts) != 0 || file.AI != nil {
		t.Errorf("optional parts that were not in the file: %+v", file)
	}
	if file.Weather {
		t.Errorf("weather was not asked for")
	}
}

// agentLayout is a layout with the block about the AI agents and nothing
// else: one provider with its quota windows, one local brain without.
const agentLayout = `{
  "title": "Home",
  "ai": {
    "name": "Agents",
    "busy": "In flight",
    "agents": ["crush", "crush-broadwell"],
    "providers": [
      {"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": ["5-hour burst", "Weekly credits"]},
      {"upstream": "llama-chat", "label": "Local brain"}
    ]
  }
}`

func TestLoadReadsTheAgentBlock(t *testing.T) {
	file, err := Load(writeLayout(t, agentLayout))
	if err != nil {
		t.Fatalf("an agent block on its own is refused: %v", err)
	}
	block := file.AI
	if block == nil {
		t.Fatal("the block did not arrive")
	}
	if block.Title() != "Agents" || block.BusyLabel() != "In flight" {
		t.Errorf("the words of the block: %q, %q", block.Title(), block.BusyLabel())
	}
	if !block.IsAgent("crush") || !block.IsAgent("crush-broadwell") {
		t.Errorf("the agents: %q", block.Agents)
	}
	for _, other := range []string{"paperless-gpt", "crush-other", "", "Crush"} {
		if block.IsAgent(other) {
			t.Errorf("%q counts as an agent", other)
		}
	}
	if len(block.Providers) != 2 {
		t.Fatalf("the providers: %+v", block.Providers)
	}
	zai := block.Providers[0]
	if zai.Upstream != "zai" || zai.Label != "Z.ai" || zai.Quota != "zai" {
		t.Errorf("the provider: %+v", zai)
	}
	if len(zai.Windows) != 2 || zai.Windows[0] != "5-hour burst" || zai.Windows[1] != "Weekly credits" {
		t.Errorf("the windows: %q", zai.Windows)
	}
	local := block.Providers[1]
	if local.Quota != "" || local.Windows != nil {
		t.Errorf("a provider without a quota got one: %+v", local)
	}
}

func TestTheAgentBlockHasWordsOfItsOwnWhenTheFileSaysNone(t *testing.T) {
	file, err := Load(writeLayout(t, `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai"}]}}`))
	if err != nil {
		t.Fatalf("refused: %v", err)
	}
	if got := file.AI.Title(); got != "AI agents" {
		t.Errorf("the name of the block: %q", got)
	}
	if got := file.AI.BusyLabel(); got != "Busy now" {
		t.Errorf("the words of the first line: %q", got)
	}
}

func TestValidateRefusesAnAgentBlockThatCouldNotCountAnAgent(t *testing.T) {
	oneProvider := `{"upstream": "zai", "label": "Z.ai"}`
	withPlan := `{"upstream": "zai", "label": "Z.ai", "quota": "zai"}`
	withWindow := `{"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": ["5-hour burst"]}`
	cases := []struct {
		name string
		text string
		want string
	}{
		{"a block without a provider", `{"ai": {"agents": ["crush"], "providers": []}}`, "ai: the block names no provider"},
		{"a block without an agent", `{"ai": {"providers": [` + oneProvider + `]}}`, "ai: the block names no agent"},
		{"an agent that is two words", `{"ai": {"agents": ["crush pool"], "providers": [` + oneProvider + `]}}`, `agent 1 is not one name without space: "crush pool"`},
		{"an agent with a space around it", `{"ai": {"agents": [" crush"], "providers": [` + oneProvider + `]}}`, "agent 1 is not one name without space"},
		{"the same agent twice", `{"ai": {"agents": ["crush", "crush"], "providers": [` + oneProvider + `]}}`, "crush is named twice as an agent"},
		{"a provider that is a label", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai"}, {"upstream": "Z.ai GLM", "label": "Z.ai"}]}}`, `provider 2 is not one name without space: "Z.ai GLM"`},
		{"the same upstream twice", `{"ai": {"agents": ["crush"], "providers": [` + oneProvider + `, ` + oneProvider + `]}}`, "upstream zai is named twice"},
		{"a provider without a label", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "  "}]}}`, "provider zai has no label"},
		{"a window without a plan", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai", "windows": ["5-hour burst"]}]}}`, "provider zai names a window but no plan at the quota board"},
		{"a plan that is a label", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai", "quota": "Z.ai GLM"}]}}`, `the plan of provider zai is not one name without space: "Z.ai GLM"`},
		{"a window that is empty", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": [" "]}]}}`, "provider zai names an empty window"},
		{"the same window twice", `{"ai": {"agents": ["crush"], "providers": [{"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": ["5-hour burst", "5-hour burst"]}]}}`, `provider zai names the window "5-hour burst" twice`},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			_, err := Load(writeLayout(t, testCase.text))
			if err == nil || !strings.Contains(err.Error(), testCase.want) {
				t.Fatalf("wanted an error with %q, got %v", testCase.want, err)
			}
		})
	}
	// A plan named without a window shows the agents of its provider and
	// no allowance: nothing to refuse. Two upstreams may read one plan.
	shared := `{"upstream": "zai-fast", "label": "Z.ai, the fast lane", "quota": "zai", "windows": ["Weekly credits"]}`
	if _, err := Load(writeLayout(t, `{"ai": {"agents": ["crush"], "providers": [`+withWindow+`, `+shared+`]}}`)); err != nil {
		t.Errorf("two upstreams over one plan: %v", err)
	}
	if _, err := Load(writeLayout(t, `{"ai": {"agents": ["crush"], "providers": [`+withPlan+`]}}`)); err != nil {
		t.Errorf("a plan without a window: %v", err)
	}
}

func TestTheAllowListsNameOnlyWhatTheLayoutLists(t *testing.T) {
	file, err := Load(writeLayout(t, goodLayout))
	if err != nil {
		t.Fatalf("refused: %v", err)
	}
	if !file.AllowsToggle("switch.monitor") {
		t.Errorf("the toggle of the layout is not allowed")
	}
	for _, other := range []string{"switch.other", "script.sleep_now", "media_player.television", ""} {
		if file.AllowsToggle(other) {
			t.Errorf("%q may be toggled", other)
		}
	}
	if !file.AllowsScript("script.sleep_now") {
		t.Errorf("the script of the layout is not allowed")
	}
	for _, other := range []string{"script.announce", "script.other", "switch.monitor"} {
		if file.AllowsScript(other) {
			t.Errorf("%q may be run", other)
		}
	}
}

func TestLabelIsTheLayoutSOrTheNameOfHomeAssistant(t *testing.T) {
	file, err := Load(writeLayout(t, goodLayout))
	if err != nil {
		t.Fatalf("refused: %v", err)
	}
	if got := file.Label(file.Groups[0].Readings, "sensor.power", "Metered power"); got != "Power now" {
		t.Errorf("a reading with a label: %q", got)
	}
	if got := file.Label(file.Groups[0].Readings, "sensor.cost", "Cost today"); got != "Cost today" {
		t.Errorf("a reading without a label: %q", got)
	}
	if got := file.Label(file.Groups[0].Readings, "sensor.elsewhere", "Somewhere else"); got != "Somewhere else" {
		t.Errorf("a reading that is not in the list: %q", got)
	}
	if got := file.Label(nil, "sensor.power", "Metered power"); got != "Metered power" {
		t.Errorf("no list at all: %q", got)
	}
}

func TestMediaActionsAreTheButtonsOfTheScreen(t *testing.T) {
	for _, action := range []string{"turn_on", "turn_off", "volume_up", "volume_down", "volume_mute", "play_pause"} {
		if !MediaActions[action] {
			t.Errorf("%s is a button of the screen", action)
		}
	}
	for _, other := range []string{"volume_set", "browse_media", "play_media", "select_source", "shuffle_set", ""} {
		if MediaActions[other] {
			t.Errorf("%s is no button of the screen", other)
		}
	}
}
