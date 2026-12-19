// Package layout is what the television shows and what it may switch: one
// file, rendered by Nix from services.television-dashboard. The dashboard
// never decides on its own which entity is worth a place on the screen, or
// which one a button may touch.
package layout

import (
	"encoding/json/v2"
	"errors"
	"fmt"
	"os"
	"regexp"
)

// Item names one entity and the words the screen uses for it. An empty
// label means Home Assistant's own name for the entity.
type Item struct {
	Entity string `json:"entity"`
	Label  string `json:"label"`
}

// Group is one set of readings that belongs together on the screen; its
// name is the line above them.
type Group struct {
	Name     string `json:"name"`
	Readings []Item `json:"readings"`
}

// Announce is the script that speaks a text on a speaker: it takes the
// text as its "message".
type Announce struct {
	Script string `json:"script"`
	Label  string `json:"label"`
}

// Layout is the whole file.
type Layout struct {
	Title    string    `json:"title"`
	Weather  bool      `json:"weather"`
	Groups   []Group   `json:"groups"`
	Toggles  []Item    `json:"toggles"`
	Scripts  []Item    `json:"scripts"`
	Announce *Announce `json:"announce"`
	// MediaPlayer is the entity the screen's media buttons drive, or ""
	// when there are none.
	MediaPlayer string `json:"mediaPlayer"`
}

// entityID is the shape of every entity id: a domain, a dot, an object id.
var entityID = regexp.MustCompile(`^[a-z_][a-z0-9_]*\.[a-z0-9_]+$`)

// Load reads and checks the layout file.
func Load(path string) (Layout, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return Layout{}, fmt.Errorf("layout: %w", err)
	}
	var file Layout
	if err := json.Unmarshal(raw, &file); err != nil {
		return Layout{}, fmt.Errorf("layout: %s is not a layout file: %w", path, err)
	}
	if err := file.Validate(); err != nil {
		return Layout{}, fmt.Errorf("layout: %s: %w", path, err)
	}
	return file, nil
}

// Validate refuses a layout the screen could not show faithfully: an entity
// id that is not one, the same entity twice, a group without a name or
// without readings.
func (l Layout) Validate() error {
	seen := map[string]string{}
	check := func(kind string, item Item) error {
		if !entityID.MatchString(item.Entity) {
			return fmt.Errorf("%s %q is not an entity id", kind, item.Entity)
		}
		if where, ok := seen[item.Entity]; ok {
			return fmt.Errorf("%s is named twice, as %s and as %s", item.Entity, where, kind)
		}
		seen[item.Entity] = kind
		return nil
	}
	if len(l.Groups) == 0 && len(l.Toggles) == 0 && len(l.Scripts) == 0 {
		return errors.New("nothing to show: no group, no toggle, no script")
	}
	for index, group := range l.Groups {
		if group.Name == "" {
			return fmt.Errorf("group %d has no name", index+1)
		}
		if len(group.Readings) == 0 {
			return fmt.Errorf("group %q has no reading", group.Name)
		}
		for _, reading := range group.Readings {
			if err := check("reading", reading); err != nil {
				return fmt.Errorf("group %q: %w", group.Name, err)
			}
		}
	}
	for _, toggle := range l.Toggles {
		if err := check("toggle", toggle); err != nil {
			return err
		}
	}
	for _, script := range l.Scripts {
		if err := check("script", script); err != nil {
			return err
		}
		if domain(script.Entity) != "script" {
			return fmt.Errorf("%s is not a script", script.Entity)
		}
	}
	if l.Announce != nil {
		if domain(l.Announce.Script) != "script" {
			return fmt.Errorf("announce: %s is not a script", l.Announce.Script)
		}
		if _, ok := seen[l.Announce.Script]; ok {
			return fmt.Errorf("%s is both a button and the announcement", l.Announce.Script)
		}
	}
	if l.MediaPlayer != "" && domain(l.MediaPlayer) != "media_player" {
		return fmt.Errorf("%s is not a media player", l.MediaPlayer)
	}
	return nil
}

func domain(entity string) string {
	for index, character := range entity {
		if character == '.' {
			return entity[:index]
		}
	}
	return entity
}

// AllowsToggle says whether a button of the layout switches the entity.
func (l Layout) AllowsToggle(entity string) bool {
	return l.lists(l.Toggles, entity)
}

// AllowsScript says whether a button of the layout runs the script.
func (l Layout) AllowsScript(entity string) bool {
	return l.lists(l.Scripts, entity)
}

func (l Layout) lists(items []Item, entity string) bool {
	for _, item := range items {
		if item.Entity == entity {
			return true
		}
	}
	return false
}

// Label is the words the screen uses for an entity: the label of the
// layout, or the name Home Assistant gives it.
func (l Layout) Label(items []Item, entity, fallback string) string {
	for _, item := range items {
		if item.Entity == entity {
			if item.Label != "" {
				return item.Label
			}
			return fallback
		}
	}
	return fallback
}

// MediaActions are the services the media buttons may call, by the name
// the browser sends. volume_set is not among them: the screen sends steps.
var MediaActions = map[string]bool{
	"turn_on":     true,
	"turn_off":    true,
	"toggle":      true,
	"volume_up":   true,
	"volume_down": true,
	"volume_mute": true,
	"play_pause":  true,
	"play":        true,
	"pause":       true,
	"stop":        true,
}
