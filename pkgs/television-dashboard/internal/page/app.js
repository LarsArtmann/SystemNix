/* The page of the television. The server sends whole snapshots of what to
   show (event stream); this file places them and sends the buttons' orders
   back. It builds every element once and only changes text afterwards, so a
   button that has the remote's focus keeps it. */
(function () {
  "use strict";

  var model = null;
  var receivedAt = 0;
  var built = {};
  var noticeTimer = null;

  function byId(id) {
    return document.getElementById(id);
  }

  function put(id, value) {
    var node = byId(id);
    if (node && node.textContent !== value) {
      node.textContent = value;
    }
  }

  function make(tag, className, text) {
    var node = document.createElement(tag);
    if (className) {
      node.className = className;
    }
    if (text !== undefined && text !== null) {
      node.textContent = text;
    }
    return node;
  }

  /* A child of the parent that exists once under its key. */
  function kept(parent, key, tag, className) {
    if (!built[key]) {
      built[key] = make(tag, className);
      parent.appendChild(built[key]);
    }
    return built[key];
  }

  function setText(node, value) {
    if (node.textContent !== value) {
      node.textContent = value;
    }
  }

  function two(value) {
    return value < 10 ? "0" + value : String(value);
  }

  /* The clock: home's time, from the server's clock, ticking on its own. */
  function tick() {
    if (!model) {
      return;
    }
    var home = new Date(
      Date.parse(model.generated) +
        (Date.now() - receivedAt) +
        model.minutesEast * 60000,
    );
    var seconds = home.getUTCSeconds();
    put("hour", two(home.getUTCHours()));
    put("minute", two(home.getUTCMinutes()));
    byId("colon").classList.toggle("is-off", seconds % 2 === 1);
  }

  function renderWeather(weather) {
    byId("weather").hidden = !weather.available;
    if (!weather.available) {
      return;
    }
    put("temperature", weather.temperature);
    put("words", weather.words);
    put("summary", weather.summary);
    var days = byId("days");
    var list = weather.days || [];
    for (var index = 0; index < list.length; index += 1) {
      var day = list[index];
      var item = kept(days, "day" + index, "li", "day");
      setText(kept(item, "day-name" + index, "span", "day-name"), day.name);
      setText(kept(item, "day-words" + index, "span", "day-words"), day.words);
      setText(kept(item, "day-range" + index, "span", "day-range"), day.range);
      var rain = kept(item, "day-rain" + index, "span", "day-rain");
      setText(rain, day.rain >= 20 ? day.rain + " % rain" : "");
    }
  }

  function renderLedger(groups) {
    var ledger = byId("ledger");
    var list = groups || [];
    for (var g = 0; g < list.length; g += 1) {
      var group = list[g];
      var section = kept(ledger, "group" + g, "section", "group");
      var heading = kept(section, "group-name" + g, "h2", "group-name");
      setText(
        kept(heading, "group-title" + g, "span", "group-title"),
        group.name,
      );
      /* A group may answer at a glance: a figure with its words, beside
         its name (how many AI agents are in flight). */
      if (group.headline) {
        var headline = kept(heading, "headline" + g, "span", "headline");
        setText(
          kept(headline, "headline-label" + g, "span", null),
          group.headline.label,
        );
        setText(
          kept(headline, "headline-value" + g, "span", "headline-value"),
          group.headline.value,
        );
        setTone(headline, group.headline.tone);
        section.classList.add("has-headline");
      }
      var readings = kept(section, "readings" + g, "dl", "readings");
      var rows = group.readings || [];
      for (var r = 0; r < rows.length; r += 1) {
        var reading = rows[r];
        var row = kept(readings, "row" + g + "-" + r, "div", "reading");
        setText(kept(row, "label" + g + "-" + r, "dt", null), reading.label);
        var value = kept(row, "value" + g + "-" + r, "dd", "value");
        setText(
          kept(value, "figure" + g + "-" + r, "span", null),
          reading.value,
        );
        setText(
          kept(value, "unit" + g + "-" + r, "span", "unit"),
          reading.unit || "",
        );
        /* The line of an allowance carries how much of it is spent as a
           thin bar under itself, and says what comes first for it. */
        if (reading.used !== undefined) {
          row.classList.add("has-quota");
          row.style.setProperty("--used", reading.used + "%");
          setText(
            kept(row, "note" + g + "-" + r, "dd", "note"),
            reading.note || "",
          );
        }
        setTone(row, reading.tone);
      }
    }
  }

  /* setTone colours a node by the tone the server gave its figure: agents
     at work in the accent of the screen, an allowance in the quota board's
     judgement of it. The other tones come off, so a figure that was
     coloured and no longer is loses its colour. */
  function setTone(node, tone) {
    node.classList.toggle("tone-accent", tone === "accent");
    node.classList.toggle("tone-success", tone === "success");
    node.classList.toggle("tone-warning", tone === "warning");
    node.classList.toggle("tone-danger", tone === "danger");
  }

  /* The ledger holds two columns. What does not fit into them the browser
     puts into a third, beyond the screen, where nobody sees it: the line
     under the screen says so instead. It reads the ledger after it was
     placed, and once the font of the screen is there to place it with. */
  function reportTheCut() {
    if (!fontsSettled) {
      return;
    }
    var ledger = byId("ledger");
    put(
      "cut",
      ledger.scrollWidth > ledger.clientWidth + 1
        ? "This screen has more to show than fits on it: its end is cut off."
        : "",
    );
  }

  var fontsSettled = !document.fonts || !document.fonts.ready;
  if (!fontsSettled) {
    document.fonts.ready.then(function () {
      fontsSettled = true;
      reportTheCut();
    });
  }

  function button(parent, key, text, attributes) {
    var node = kept(parent, key, "button", "button");
    node.type = "button";
    for (var name in attributes) {
      if (Object.prototype.hasOwnProperty.call(attributes, name)) {
        node.setAttribute(name, attributes[name]);
      }
    }
    setText(node, text);
    return node;
  }

  function renderControls() {
    var controls = byId("controls");
    var toggles = model.toggles || [];
    for (var t = 0; t < toggles.length; t += 1) {
      var toggle = toggles[t];
      var node = button(controls, "toggle" + t, toggle.label, {
        "data-kind": "toggle",
        "data-entity": toggle.entity,
        "aria-pressed": toggle.on ? "true" : "false",
      });
      node.disabled = !toggle.available;
    }

    var scripts = model.scripts || [];
    for (var s = 0; s < scripts.length; s += 1) {
      var script = scripts[s];
      var run = button(controls, "script" + s, script.label, {
        "data-kind": "script",
        "data-entity": script.entity,
      });
      run.disabled = !script.available;
    }

    if (model.announce) {
      var form = kept(controls, "announce", "form", "announce");
      var field = kept(form, "announce-label", "label", "visually-hidden");
      field.setAttribute("for", "say");
      setText(field, model.announce.label);
      var input = kept(form, "announce-input", "input", null);
      input.id = "say";
      input.type = "text";
      input.maxLength = 500;
      input.autocomplete = "off";
      input.placeholder = model.announce.label;
      var send = kept(form, "announce-send", "button", "button");
      send.type = "submit";
      send.textContent = "Say it";
    }

    var media = byId("controls-media");
    if (model.media) {
      if (!media) {
        media = make("div", "media");
        media.id = "controls-media";
        controls.appendChild(media);
      }
      var player = model.media;
      var power = button(
        media,
        "media-power",
        player.on ? "Turn off" : "Turn on",
        {
          "data-kind": "media",
          "data-action": player.on ? "turn_off" : "turn_on",
        },
      );
      power.classList.add("symbol");
      button(media, "media-down", "−", {
        "data-kind": "media",
        "data-action": "volume_down",
      }).classList.add("symbol");
      button(media, "media-up", "+", {
        "data-kind": "media",
        "data-action": "volume_up",
      }).classList.add("symbol");
      button(media, "media-mute", player.muted ? "Muted" : "Mute", {
        "data-kind": "media",
        "data-action": "volume_mute",
      });
      button(media, "media-pause", "Play or pause", {
        "data-kind": "media",
        "data-action": "play_pause",
      });
      var state = player.title || player.app || player.state;
      var volume = player.volume >= 0 ? " " + player.volume + " %" : "";
      setText(kept(media, "media-state", "p", "media-state"), state + volume);
    } else if (media) {
      media.hidden = true;
    }
  }

  function renderProblems() {
    var holder = byId("problems");
    var list = model.problems || [];
    for (var index = 0; index < list.length; index += 1) {
      setText(kept(holder, "problem" + index, "p", null), list[index]);
    }
    for (
      var extra = list.length;
      byId("problems").children.length > extra;
      extra += 1
    ) {
      delete built["problem" + extra];
      holder.removeChild(holder.lastChild);
    }
  }

  function render(next) {
    model = next;
    receivedAt = Date.now();
    document.title = model.title || "Home";
    put("date", model.date);
    renderWeather(model.weather || {});
    renderLedger(model.groups);
    renderControls();
    renderProblems();
    reportTheCut();
    tick();
  }

  function notice(text) {
    put("notice", text);
    if (noticeTimer) {
      clearTimeout(noticeTimer);
    }
    noticeTimer = setTimeout(function () {
      put("notice", "");
    }, 6000);
  }

  function post(path, body) {
    fetch(path, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    })
      .then(function (response) {
        if (!response.ok) {
          throw new Error(response.status);
        }
      })
      .catch(function () {
        notice(
          "That did not go through. Home Assistant may be starting, or the screen lost its connection.",
        );
      });
  }

  byId("controls").addEventListener("click", function (event) {
    var target = event.target;
    while (
      target &&
      target !== this &&
      !(target instanceof HTMLButtonElement)
    ) {
      target = target.parentNode;
    }
    if (
      !(target instanceof HTMLButtonElement) ||
      target.disabled ||
      target.type === "submit"
    ) {
      return;
    }
    var kind = target.getAttribute("data-kind");
    if (kind === "toggle" || kind === "script") {
      post("/api/" + kind, { entity: target.getAttribute("data-entity") });
    } else if (kind === "media") {
      post("/api/media", { action: target.getAttribute("data-action") });
    }
  });

  byId("controls").addEventListener("submit", function (event) {
    if (!event.target || event.target.className.indexOf("announce") < 0) {
      return;
    }
    event.preventDefault();
    var input = byId("say");
    var message = input.value.trim();
    if (message === "") {
      return;
    }
    input.value = "";
    post("/api/announce", { message: message });
  });

  window.addEventListener("online", function () {
    source.close();
    source = listen();
  });

  window.addEventListener("resize", reportTheCut);

  var lastSnapshot = Date.now();
  var streamBegan = Date.now();
  var source = listen();

  /* A stream can die without the browser saying so: it can wait for an
     answer that never comes, or hold a connection that carries nothing
     anymore. Every five seconds the page looks: a stream that is not open
     for fifteen seconds, or open without a snapshot for two minutes, is
     replaced by a new one. */
  setInterval(function () {
    var now = Date.now();
    var stuck =
      source.readyState !== EventSource.OPEN
        ? now - streamBegan > 15000
        : now - lastSnapshot > 120000;
    if (stuck) {
      source.close();
      source = listen();
    }
  }, 5000);

  /* The service is deployed again while this page stays open for days: the
     files it was loaded from are then older than the ones served. The page
     knows its own version (a meta the service fills in); each time the stream
     comes back, as it does after a restart of the service, the page asks for
     the version served and loads itself again when that moved. */
  function followADeploy() {
    var own = document.querySelector('meta[name="page-version"]');
    if (!own || !own.content) {
      return;
    }
    fetch("/page-version", { cache: "no-store" })
      .then(function (answer) {
        return answer.ok ? answer.text() : "";
      })
      .then(function (served) {
        served = served.trim();
        if (served && served !== own.content) {
          location.reload();
        }
      })
      .catch(function () {
        /* Asked and not answered: the next reconnect asks again. */
      });
  }

  function listen() {
    var stream = new EventSource("/events");
    streamBegan = Date.now();
    lastSnapshot = Date.now();
    stream.addEventListener("snapshot", function (event) {
      lastSnapshot = Date.now();
      render(JSON.parse(event.data));
    });
    stream.onerror = function () {
      /* The browser reconnects by itself after a lost connection; the line
         says what is happening meanwhile. */
      notice(
        "The connection to the server of this screen is lost; it reconnects by itself.",
      );
      if (stream.readyState === EventSource.CLOSED) {
        /* Not always by itself: an answer that is no stream, as the 502 of
           the proxy while the service starts again, ends the stream for good
           in the browser, which never asks again. The page asks again
           itself, until the service answers. */
        stream.close();
        setTimeout(function () {
          if (source === stream) {
            source = listen();
          }
        }, 3000);
      }
    };
    stream.onopen = function () {
      put("notice", "");
      followADeploy();
    };
    return stream;
  }

  setInterval(tick, 250);
  tick();
})();
