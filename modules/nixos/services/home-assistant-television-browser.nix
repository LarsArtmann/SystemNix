#
# The browser of the television, remote-controlled from Home Assistant.
#
# Home Assistant's LG webOS integration (the pairing module next to this file
# pairs the set) opens no page and moves no pointer: its services know a few
# buttons and pass SSAP requests through. webOS keeps pointer, click and
# scroll on a second websocket, the input socket, that only a paired client
# reaches; one frame is one step and gets no answer.
#
# The dashboard is the touchpad: the card of the webos_pointer component
# (pkgs/home-assistant-webos-pointer.nix) keeps one socket of its own to the
# set through the stock integration's pairing and sends a pointer's every
# frame as it is dragged, a click as it is tapped; its buttons take the set's
# sources and keys from the player's own list. That component types nothing
# and scrolls by no gesture, so the six scripts stay for those: one run of one
# client is one command (it opens a session with the key of Home Assistant's
# own pairing record, registers, asks for the input socket, sends its frames
# and closes) behind a shell_command, and the view "Browser" puts them under
# the pad. The arrows of the first dashboard are the second view, "Arrows",
# until the pad is proven on the set.
#
#   services.home-assistant.television-browser.enable   on evo-x2, next to services.home-assistant.television.enable
#   the scripts                                   script.television_browser_{open,move,scroll,click,key,type}
#   the component                                 webos_pointer (its config entry is imported from its YAML block; the side channel stays off: HA itself serves no TLS)
#   the dashboard                                 /tv-browser ("TV browser"): the views "Remote" and "Arrows"
#   runbook                                       docs/services/lg-tv.md, "The browser remote"
_: {
  flake.nixosModules.home-assistant-television-browser =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.home-assistant.television-browser;
      ha = config.services.home-assistant;
      television = config.services.home-assistant.television;

      # The key of Home Assistant's pairing record: the same file the pairing
      # step writes, so the remote needs no pairing of its own.
      keyFile = "${television.stateDirectory}/client_key";

      # The component of the touchpad card (its pointer socket goes through
      # the stock integration's own pairing, so it holds no key either); the
      # base module puts it among the custom components.
      webosPointer = pkgs.callPackage ../../../pkgs/home-assistant-webos-pointer.nix { };

      inputClient = pkgs.writeText "home-assistant-television-input.py" ''
        """Send pointer, scroll and click input to the television's browser.

        Usage: python television-input.py --key <file> --address <host:port> --permissions <A,B,C> <command> [arguments]

            move <dx> <dy> [<times>]     one pointer step per time, in the direction of dx and dy
            scroll <dx> <dy> [<times>]   one page step per time; dy below 0 scrolls down
            click [<times>]              a click of the pointer, per time

        The three commands Home Assistant's webostv integration has no service for.
        The rest of the browser remote (docs/services/lg-tv.md, "The browser") goes
        through the integration's own connection; these need an input socket, which
        the integration keeps for itself.

        One run is one session: it opens the television's websocket over TLS, sends
        the hello every client starts with, registers with the key of Home
        Assistant's pairing record, asks for the input socket of that session, sends
        its frames and closes both sockets again. Nothing stays on the television,
        and a second session of the same key leaves the integration's alone (read on
        the set on 2026-12-21). The key is read from its file and never printed.

        Exit 0 when every frame was sent, 1 when the television could not be reached
        or refused the key, 2 on an argument the commands do not take.
        """

        import argparse
        import base64
        import json
        import secrets
        import socket
        import ssl
        import struct
        import sys
        import time
        from pathlib import Path

        # The largest value a frame carries. Read on the set on 2026-12-21: a move of
        # 50 or more moved nothing in one run and a whole step in another.
        VALUE_LIMIT = 49
        TIMES_LIMIT = 40
        # How long one connection or one answer may take.
        TIMEOUT = 8
        # The input socket answers no frame. A run waits this long after its last one
        # before it closes, so the television has read every frame first.
        SETTLE = 0.25

        MANIFEST = {
            "appVersion": "1.1",
            "manifestVersion": 1,
            "signed": {
                "appId": "io.homeassistant",
                "created": "20261221",
                "localizedAppNames": {"": "Home Assistant"},
                "localizedVendorNames": {"": "SystemNix"},
                "permissions": [],
                "vendorId": "systemnix",
            },
        }
        TEMPLATES = {
            "move": "type:move\ndx:{}\ndy:{}\ndown:0\n\n",
            "scroll": "type:scroll\ndx:{}\ndy:{}\n\n",
            "click": "type:click\n\n",
        }


        class TelevisionError(Exception):
            """The television could not be reached, or it refused the key."""


        def read_exactly(connection, count):
            data = b""
            while len(data) < count:
                piece = connection.recv(count - len(data))
                if not piece:
                    raise TelevisionError("the television closed the connection")
                data += piece
            return data


        def load(text):
            """One message of the television as a dictionary."""
            try:
                answer = json.loads(text)
            except ValueError as error:
                raise TelevisionError(f"the television sent no message but {text[:80]!r}") from error
            if not isinstance(answer, dict):
                raise TelevisionError(f"the television sent no message but {text[:80]!r}")
            return answer


        class Socket:
            """One websocket over TLS: text frames out and in; a ping is answered, a close ends the receive.

            The television's certificate is its own and signed by nobody, so it is not verified: Home Assistant's
            integration connects the same way.
            """

            def __init__(self, address):
                scheme, _, rest = address.partition("://")
                authority, _, path = rest.partition("/")
                host, _, port = authority.rpartition(":")
                if scheme != "wss" or not host or not port.isdigit():
                    raise TelevisionError(f"not the address of a websocket: {address}")
                try:
                    plain = socket.create_connection((host, int(port)), TIMEOUT)
                except OSError as error:
                    raise TelevisionError(f"the television at {authority} does not answer ({error.strerror or error})") from error
                try:
                    plain.settimeout(TIMEOUT)
                    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
                    context.check_hostname = False
                    context.verify_mode = ssl.CERT_NONE
                    self.connection = context.wrap_socket(plain, server_hostname=host)
                    challenge = base64.b64encode(secrets.token_bytes(16)).decode()
                    self.connection.sendall(
                        (
                            f"GET /{path} HTTP/1.1\r\nHost: {authority}\r\nUpgrade: websocket\r\n"
                            f"Connection: Upgrade\r\nSec-WebSocket-Key: {challenge}\r\nSec-WebSocket-Version: 13\r\n\r\n"
                        ).encode()
                    )
                    answer = b""
                    while b"\r\n\r\n" not in answer:
                        answer += read_exactly(self.connection, 1)
                except (OSError, TelevisionError) as error:
                    plain.close()
                    raise TelevisionError(f"the television at {authority} did not open the websocket ({error})") from error
                status = answer.split(b"\r\n", 1)[0].decode(errors="replace")
                if " 101 " not in status:
                    plain.close()
                    raise TelevisionError(f"the television at {authority} refused the websocket handshake ({status})")

            def send_frame(self, payload, kind):
                """One masked frame: every frame a client sends is masked (RFC 6455)."""
                mask = secrets.token_bytes(4)
                length = len(payload)
                if length < 126:
                    header = bytes([0x80 | kind, 0x80 | length])
                elif length < 65536:
                    header = bytes([0x80 | kind, 0x80 | 126]) + struct.pack("!H", length)
                else:
                    header = bytes([0x80 | kind, 0x80 | 127]) + struct.pack("!Q", length)
                shielded = bytes(byte ^ mask[index % 4] for index, byte in enumerate(payload))
                self.connection.sendall(header + mask + shielded)

            def send(self, text):
                self.send_frame(text.encode(), 0x1)

            def receive(self):
                """The next text message; None once the television closed the websocket."""
                message = b""
                while True:
                    first, second = read_exactly(self.connection, 2)
                    final, kind = first & 0x80, first & 0x0F
                    length = second & 0x7F
                    if length == 126:
                        (length,) = struct.unpack("!H", read_exactly(self.connection, 2))
                    elif length == 127:
                        (length,) = struct.unpack("!Q", read_exactly(self.connection, 8))
                    frame = read_exactly(self.connection, length)
                    if second & 0x80:
                        mask = read_exactly(self.connection, 4)
                        frame = bytes(byte ^ mask[index % 4] for index, byte in enumerate(frame))
                    if kind == 0x8:
                        return None
                    if kind == 0x9:
                        self.send_frame(frame, 0xA)
                        continue
                    if kind == 0xA:
                        continue
                    message += frame
                    if final:
                        return message.decode()

            def close(self):
                try:
                    self.send_frame(b"", 0x8)
                except OSError:
                    pass
                self.connection.close()


        class Television:
            """One registered session, and the input socket it asks for."""

            def __init__(self, address, key, permissions):
                self.address = "wss://" + address
                self.key = key
                self.permissions = permissions
                self.main = None
                self.pointer = None

            def open(self):
                self.main = Socket(self.address)
                self.main.send(json.dumps({"id": "hello", "type": "hello", "payload": {}}))
                hello = load(self.main.receive() or "")
                if hello.get("type") != "hello":
                    raise TelevisionError(f"the television answered {hello.get('type')} to the hello")
                self.main.send(
                    json.dumps(
                        {
                            "id": "register_0",
                            "type": "register",
                            "payload": {
                                "forcePairing": False,
                                "pairingType": "PROMPT",
                                "client-key": self.key,
                                "manifest": {**MANIFEST, "permissions": sorted(self.permissions)},
                            },
                        }
                    )
                )
                answer = load(self.main.receive() or "")
                if answer.get("type") != "registered":
                    raise TelevisionError(
                        "the television refused Home Assistant's pairing key ("
                        + str(answer.get("error", answer))
                        + "): its pairing record is missing or was removed on the set; the pairing step runs again "
                        "when Home Assistant starts"
                    )

            def request(self, uri):
                """The answer to one request of the session: a refusal is an error that names the television's reason."""
                self.main.send(json.dumps({"id": "request", "type": "request", "uri": "ssap://" + uri, "payload": {}}))
                while True:
                    answer = load(self.main.receive() or "")
                    if answer.get("id") != "request":
                        continue
                    if "error" in answer:
                        raise TelevisionError(
                            f"the television refused {uri.rsplit('/', 1)[-1]} ({answer['error']}): the run registered "
                            "with fewer permissions than the pairing record holds"
                        )
                    return answer

            def input(self):
                path = (self.request("com.webos.service.networkinput/getPointerInputSocket").get("payload") or {}).get("socketPath", "")
                if not path:
                    raise TelevisionError("the television named no input socket")
                # Over TLS the television answers a full address; a bare path goes with the session's own.
                if "://" not in path:
                    path = self.address + path
                self.pointer = Socket(path)

            def send(self, frame):
                self.pointer.send(frame)

            def settle(self, seconds):
                """Answer what the input socket sends while the television reads the frames: a ping with a pong."""
                deadline = time.monotonic() + seconds
                while True:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0:
                        return
                    self.pointer.connection.settimeout(remaining)
                    try:
                        if self.pointer.receive() is None:
                            return
                    except TimeoutError:
                        return

            def close(self):
                for connection in (self.pointer, self.main):
                    if connection is not None:
                        connection.close()


        def whole(text, name, limit):
            """An integer of at most limit in either direction, or the run ends with a usage message."""
            try:
                value = int(text)
            except ValueError:
                raise argparse.ArgumentTypeError(f"{name} must be a whole number, not {text!r}") from None
            if abs(value) > limit:
                raise argparse.ArgumentTypeError(f"{name} must be between -{limit} and {limit}, not {value}")
            return value


        def count(text):
            value = whole(text, "times", TIMES_LIMIT)
            if value < 1:
                raise argparse.ArgumentTypeError(f"times must be at least 1, not {value}")
            return value


        def frames_of(command, arguments):
            """The frames of one command: one per time."""
            wanted = 0 if command == "click" else 2
            if len(arguments) not in (wanted, wanted + 1):
                raise argparse.ArgumentTypeError(
                    f"{command} takes {'no' if wanted == 0 else 'two'} values and, optionally, times"
                )
            values = [whole(value, "dx" if index == 0 else "dy", VALUE_LIMIT) for index, value in enumerate(arguments[:wanted])]
            if command == "move" and values == [0, 0]:
                raise argparse.ArgumentTypeError("a move of 0 0 moves nothing: give a direction")
            if command == "scroll" and values == [0, 0]:
                raise argparse.ArgumentTypeError("a scroll of 0 0 scrolls nothing: give a direction (up is positive, down is negative)")
            times = count(arguments[wanted]) if len(arguments) > wanted else 1
            return [TEMPLATES[command].format(*values)] * times


        def main(argv):
            parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
            parser.add_argument("--key", required=True, help="the file that holds Home Assistant's pairing key")
            parser.add_argument("--address", required=True, help="host and port of the television's websocket")
            parser.add_argument("--permissions", required=True, help="comma separated, the permissions of the pairing record")
            parser.add_argument("command", choices=sorted(TEMPLATES))
            parser.add_argument("arguments", nargs="*", metavar="values")
            options = parser.parse_args(argv[1:])
            try:
                frames = frames_of(options.command, options.arguments)
            except argparse.ArgumentTypeError as error:
                parser.error(str(error))

            try:
                key = Path(options.key).read_text().strip()
            except OSError as error:
                print(
                    f"television-input: no pairing key at {options.key} ({error.strerror}): "
                    "the television is not paired with Home Assistant",
                    file=sys.stderr,
                )
                return 1
            if not key:
                print(
                    f"television-input: the pairing key at {options.key} is empty: the television is not paired with Home Assistant",
                    file=sys.stderr,
                )
                return 1

            television = Television(options.address, key, [name for name in options.permissions.split(",") if name])
            try:
                television.open()
                television.input()
                for frame in frames:
                    television.send(frame)
                television.settle(SETTLE)
            except (TelevisionError, OSError) as error:
                print(f"television-input: {error}", file=sys.stderr)
                return 1
            finally:
                television.close()
            print(f"{len(frames)} {options.command} frame(s) sent to the television")
            return 0


        if __name__ == "__main__":
            sys.exit(main(sys.argv))
      '';

      permissions = lib.concatStringsSep "," television.permissions;

      # One shell_command template: Jinja renders the values, Home Assistant
      # splits the line (there is no shell), and the client refuses anything
      # but a small integer, so nothing a caller passes becomes an argument.
      inputCommand =
        values:
        lib.trim ''
          ${pkgs.python3}/bin/python ${inputClient} --key ${keyFile} --address ${television.host}:${toString cfg.websocketPort} --permissions ${permissions} ${values}
        '';

      player = cfg.mediaPlayer;

      # The guard every script of the remote starts with: a set that is off,
      # has no state yet or is unreachable gets nothing.
      guard = what: {
        choose = [
          {
            conditions = {
              condition = "template";
              value_template = "{{ not (has_value('${player}') and not is_state('${player}', 'off') and not is_state('${player}', 'unavailable')) }}";
            };
            sequence = [
              { stop = "The television is off or not reachable, so its browser cannot ${what}."; }
            ];
          }
        ];
      };

      # After a run of the client: its own words end the script when it failed.
      clientFailed = what: {
        choose = [
          {
            conditions = {
              condition = "template";
              value_template = "{{ client.returncode != 0 }}";
            };
            sequence = [
              { stop = "The browser remote of the television could not ${what}: {{ client.stderr | trim }}"; }
            ];
          }
        ];
      };

      # A call without the field its command is made of stops with a message:
      # Home Assistant's own error for a missing field names a template.
      needs = field: message: {
        choose = [
          {
            conditions = {
              condition = "template";
              value_template = "{{ ${field} is not defined }}";
            };
            sequence = [ { stop = message; } ];
          }
        ];
      };

      scripts = {
        television_browser_open = {
          alias = "TV browser: open a page";
          mode = "single";
          max = 10;
          fields.url = {
            selector.text.type = "text";
          };
          sequence = [
            (guard "open a page")
          ]
          ++ [
            {
              action = "webostv.command";
              target.entity_id = player;
              data = {
                command = "system.launcher/open";
                payload.target = "{{ url if url is defined and url else states('input_text.television_browser_url') }}";
              };
            }
          ];
        };

        # One step is 4 px on Fine (the integration's own arrow buttons), about
        # 31 px on Aim and about 58 px on Travel (one client frame per step).
        television_browser_move = {
          alias = "TV browser: move the pointer";
          mode = "queued";
          max = 10;
          fields = {
            direction = {
              selector.select.options = [
                "up"
                "down"
                "left"
                "right"
              ];
            };
            steps = {
              default = 1;
              selector.number = {
                min = 1;
                max = 20;
                mode = "box";
                step = 1;
              };
            };
          };
          sequence = [
            (guard "move the pointer")
            (needs "direction" "The move needs a direction: up, down, left or right.")
          ]
          ++ [
            {
              variables = {
                count = "{{ steps | int(1) }}";
                dx = "{{ {'left': -1, 'right': 1}.get(direction, 0) * (10 if states('input_select.television_browser_step') == 'Travel' else 5) }}";
                dy = "{{ {'up': -1, 'down': 1}.get(direction, 0) * (10 if states('input_select.television_browser_step') == 'Travel' else 5) }}";
                button = "{{ {'up': 'UP', 'down': 'DOWN', 'left': 'LEFT', 'right': 'RIGHT'}[direction] }}";
              };
            }
            {
              choose = [
                {
                  conditions = {
                    condition = "state";
                    entity_id = "input_select.television_browser_step";
                    state = "Fine";
                  };
                  sequence = [
                    {
                      repeat = {
                        count = "{{ count }}";
                        sequence = [
                          {
                            action = "webostv.button";
                            target.entity_id = player;
                            data.button = "{{ button }}";
                          }
                        ];
                      };
                    }
                  ];
                }
              ];
              default = [
                {
                  action = "shell_command.television_input_move";
                  data = {
                    dx = "{{ dx | int }}";
                    dy = "{{ dy | int }}";
                    times = "{{ count | int }}";
                  };
                  response_variable = "client";
                }
              ]
              ++ [ (clientFailed "move the pointer") ];
            }
          ];
        };

        # One scroll frame is one step of about 53 px whatever its value; a
        # negative dy scrolls down. Five steps a tap, twenty a hold.
        television_browser_scroll = {
          alias = "TV browser: scroll the page";
          mode = "queued";
          max = 10;
          fields = {
            direction = {
              selector.select.options = [
                "up"
                "down"
              ];
            };
            steps = {
              default = 5;
              selector.number = {
                min = 1;
                max = 40;
                mode = "box";
                step = 1;
              };
            };
          };
          sequence = [
            (guard "scroll the page")
            (needs "direction" "The scroll needs a direction: up or down.")
          ]
          ++ [
            { variables.dy = "{{ 10 if direction == 'up' else -10 }}"; }
            {
              action = "shell_command.television_input_scroll";
              data = {
                dx = 0;
                dy = "{{ dy | int }}";
                times = "{{ steps | int(5) }}";
              };
              response_variable = "client";
            }
          ]
          ++ [ (clientFailed "scroll the page") ];
        };

        television_browser_click = {
          alias = "TV browser: click at the pointer";
          mode = "single";
          max = 10;
          sequence = [
            (guard "click at the pointer")
          ]
          ++ [
            {
              action = "shell_command.television_input_click";
              data.times = 1;
              response_variable = "client";
            }
          ]
          ++ [ (clientFailed "click at the pointer") ];
        };

        television_browser_key = {
          alias = "TV browser: send a key";
          mode = "queued";
          max = 10;
          fields.key = {
            selector.select.options = [
              "back"
              "home"
              "enter"
            ];
          };
          sequence = [
            (guard "take that key")
            (needs "key" "The key needs a name: back, home or enter.")
          ]
          ++ [
            {
              variables.button = "{{ {'back': 'BACK', 'home': 'HOME', 'enter': 'ENTER'}[key] }}";
            }
            {
              action = "webostv.button";
              target.entity_id = player;
              data.button = "{{ button }}";
            }
          ];
        };

        # Text goes in as the television's own keyboards type it: into the
        # field that has the focus on the page (a click into it comes first).
        television_browser_type = {
          alias = "TV browser: type text";
          mode = "queued";
          max = 10;
          fields.text = {
            selector.text.type = "text";
          };
          sequence = [
            (guard "type text")
          ]
          ++ [
            {
              action = "webostv.command";
              target.entity_id = player;
              data = {
                command = "com.webos.service.ime/insertText";
                payload = {
                  text = "{{ text if text is defined and text else states('input_text.television_browser_text') }}";
                  replace = false;
                };
              };
            }
          ];
        };
      };

      dashboardId = "tv-browser";
      dashboardFile = "${dashboardId}.yaml";

      # A button of the dashboard: one tap runs a script of the remote, a
      # held one runs it with more steps.
      scriptButton =
        {
          script,
          name,
          icon,
          tap ? { },
          hold ? null,
        }:
        {
          type = "button";
          inherit name icon;
          entity = "script.${script}";
          show_state = false;
          tap_action = {
            action = "call-service";
            service = "script.${script}";
            data = tap;
          };
        }
        // (lib.optionalAttrs (hold != null) {
          hold_action = {
            action = "call-service";
            service = "script.${script}";
            data = hold;
          };
        });

      moveButton =
        direction: icon:
        scriptButton {
          script = "television_browser_move";
          name = lib.toUpper direction;
          inherit icon;
          tap = {
            inherit direction;
            steps = 1;
          };
          hold = {
            inherit direction;
            steps = 5;
          };
        };

      scrollButton =
        direction: icon:
        scriptButton {
          script = "television_browser_scroll";
          name = "Scroll ${lib.toUpper direction}";
          inherit icon;
          tap = {
            inherit direction;
            steps = 5;
          };
          hold = {
            inherit direction;
            steps = 20;
          };
        };

      stepButton = step: icon: {
        type = "button";
        name = step;
        inherit icon;
        entity = "input_select.television_browser_step";
        show_state = false;
        tap_action = {
          action = "call-service";
          service = "input_select.select_option";
          target.entity_id = "input_select.television_browser_step";
          data.option = step;
        };
      };

      row = cards: {
        type = "horizontal-stack";
        inherit cards;
      };

      heading = text: {
        type = "heading";
        heading = text;
        heading_style = "subtitle";
      };

      # The notice for a set that is off or not reachable. A conditional
      # card takes a LIST of conditions, each one OR of the states below: the
      # first form of this card had the OR object as the list itself, which
      # the page cannot iterate, so the notice showed on no state.
      offNotice = {
        type = "conditional";
        conditions = [
          {
            condition = "or";
            conditions = [
              {
                condition = "state";
                entity_id = player;
                state = "off";
              }
              {
                condition = "state";
                entity_id = player;
                state = "unavailable";
              }
            ];
          }
        ];
        card = {
          type = "markdown";
          content = "The television is off or not reachable. Nothing is sent to it; turn it on first.";
        };
      };

      # The touchpad: the component webos_pointer (pkgs/home-assistant-webos-pointer.nix)
      # keeps one pointer socket open per set through the stock
      # integration's own pairing and serves this card. A drag moves the
      # pointer, a tap clicks, the rows around the pad hold the remote's
      # buttons and a tile per source of the set. What the card leaves out
      # stays on this page below it: typing, a page's address, scrolling.
      touchpad = {
        type = "custom:webos-touchpad";
        entity = player;
        # The set lists 35 sources; the card shows these, in this order.
        source_order = [
          "Web Browser"
          "Chromium Browser"
          "Home Dashboard"
          "YouTube"
          "Netflix"
          "HDMI 1"
          "HDMI 2"
        ];
        hdmi_inputs = 2;
        # No Live TV button, no channel buttons and no number pad: the set
        # is a screen on the desk.
        live_tv = false;
        tv_controls = "never";
        keypad = false;
        # The component's second door (a websocket of its own, for the
        # phone's app) stays shut: the card speaks through Home Assistant's
        # socket behind the proxy, and 0 is its "never".
        side_port = 0;
        # The card's height as the browser reads it: on a phone what its rows
        # need (the browser's cards stay on the first screen), on a larger
        # screen most of the window's height, so the pad fills the column
        # beside them instead of a third of it.
        height = "max(520px, min(72vh, 52vw, 760px))";
      };

      # The browser's own cards: a page's address, text, and scrolling (the
      # card has no scroll gesture and no keyboard of its own).
      browserCards = [
        (heading "Browser")
        (row [
          (scriptButton {
            script = "television_browser_open";
            name = "Open";
            icon = "mdi:open-in-new";
          })
          (scriptButton {
            script = "television_browser_type";
            name = "Type";
            icon = "mdi:keyboard-outline";
          })
          (scriptButton {
            script = "television_browser_key";
            name = "Enter";
            icon = "mdi:keyboard-return";
            tap = {
              key = "enter";
            };
          })
        ])
        {
          type = "entities";
          entities = [
            "input_text.television_browser_url"
            "input_text.television_browser_text"
          ];
        }
        (row [
          (scrollButton "up" "mdi:chevron-double-up")
          (scrollButton "down" "mdi:chevron-double-down")
        ])
      ];

      # The arrows: one tap is one step of the pointer (a held button takes
      # five), the step size is chosen above the pad. The touchpad moves the
      # pointer by dragging; these stay as the page's second view.
      arrowCards = [
        (row [
          (scriptButton {
            script = "television_browser_open";
            name = "Open";
            icon = "mdi:open-in-new";
          })
          (scriptButton {
            script = "television_browser_key";
            name = "Back";
            icon = "mdi:arrow-left";
            tap = {
              key = "back";
            };
          })
          (scriptButton {
            script = "television_browser_key";
            name = "Home";
            icon = "mdi:home";
            tap = {
              key = "home";
            };
          })
          (scriptButton {
            script = "television_browser_type";
            name = "Type";
            icon = "mdi:keyboard-outline";
          })
          (scriptButton {
            script = "television_browser_key";
            name = "Enter";
            icon = "mdi:keyboard-return";
            tap = {
              key = "enter";
            };
          })
        ])
        {
          type = "entities";
          entities = [
            "input_text.television_browser_url"
            "input_text.television_browser_text"
            "input_select.television_browser_step"
          ];
        }
        (row [
          (scrollButton "up" "mdi:chevron-double-up")
          (moveButton "up" "mdi:chevron-up")
          (scrollButton "down" "mdi:chevron-double-down")
        ])
        (row [
          (moveButton "left" "mdi:chevron-left")
          (scriptButton {
            script = "television_browser_click";
            name = "Click";
            icon = "mdi:cursor-default-click";
          })
          (moveButton "right" "mdi:chevron-right")
        ])
        (row [
          (stepButton "Fine" "mdi:vector-point")
          (moveButton "down" "mdi:chevron-down")
          (stepButton "Travel" "mdi:arrow-expand-all")
        ])
      ];

      dashboard = {
        title = "TV browser";
        views = [
          {
            title = "Remote";
            cards = [
              offNotice
              touchpad
            ]
            ++ browserCards;
          }
          {
            title = "Arrows";
            cards = [
              offNotice
            ]
            ++ arrowCards;
          }
        ];
      };

      dashboardYaml = (pkgs.formats.yaml { }).generate dashboardFile dashboard;

      # Every entity the dashboard names must be this module's own or the
      # media player: a mistyped name would be a card that runs nothing.
      entitiesNamedIn =
        card:
        if builtins.isAttrs card then
          (lib.optionals (card ? entity && builtins.isString card.entity) [ card.entity ])
          ++ (lib.optionals (card ? entity_id && builtins.isString card.entity_id) [ card.entity_id ])
          ++ (lib.optionals (card ? service && lib.hasPrefix "script." card.service) [ card.service ])
          ++ (lib.optionals (card ? entities) (builtins.filter builtins.isString card.entities))
          ++ lib.concatMap entitiesNamedIn (
            builtins.attrValues (
              removeAttrs card [
                "entity"
                "entity_id"
                "service"
                "entities"
              ]
            )
          )
        else if builtins.isList card then
          lib.concatMap entitiesNamedIn card
        else
          [ ];
      ownEntities = [
        player
      ]
      ++ map (name: "script.${name}") (builtins.attrNames scripts)
      ++ [
        "input_text.television_browser_url"
        "input_text.television_browser_text"
        "input_select.television_browser_step"
      ];
      unknownEntities = builtins.filter (entity: !builtins.elem entity ownEntities) (
        lib.unique (entitiesNamedIn dashboard.views)
      );

      # Every `custom:` card type the dashboard names must be one the base
      # module has a defining file for (services.home-assistant.customCards):
      # the page shows "Custom element doesn't exist" and nothing fails at
      # build time otherwise.
      customTypesNamedIn =
        value:
        if builtins.isAttrs value then
          (lib.optionals (builtins.isString (value.type or null) && lib.hasPrefix "custom:" value.type) [
            (lib.removePrefix "custom:" value.type)
          ])
          ++ lib.concatMap customTypesNamedIn (builtins.attrValues value)
        else if builtins.isList value then
          lib.concatMap customTypesNamedIn value
        else
          [ ];
      registeredCards = map (card: card.type) ha.customCards;
      unregisteredCards = builtins.filter (type: !builtins.elem type registeredCards) (
        lib.unique (customTypesNamedIn dashboard.views)
      );

      # A conditional card takes a list of conditions: the page iterates
      # it, so one bare condition object in its place is a card that shows
      # on no state and names no error.
      malformedConditionals =
        value:
        if builtins.isAttrs value then
          (lib.optionals (value.type or null == "conditional" && !builtins.isList (value.conditions or null))
            [
              value
            ]
          )
          ++ lib.concatMap malformedConditionals (builtins.attrValues value)
        else if builtins.isList value then
          lib.concatMap malformedConditionals value
        else
          [ ];

      browserConfig = {
        # The component of the touchpad card. Its YAML block makes it set
        # itself up as one config entry at the first start (nothing is added
        # in the interface); the side channel, a websocket of its own on a
        # port, is off: the card speaks through Home Assistant's socket.
        webos_pointer.side_channel = false;
        shell_command = {
          television_input_move = lib.trim (
            inputCommand "move {{ dx | default(0) | int }} {{ dy | default(0) | int }} {{ times | default(1) | int }}"
          );
          television_input_scroll = lib.trim (
            inputCommand "scroll {{ dx | default(0) | int }} {{ dy | default(0) | int }} {{ times | default(1) | int }}"
          );
          television_input_click = lib.trim (inputCommand "click {{ times | default(1) | int }}");
        };
        input_text = {
          television_browser_url = {
            name = "TV browser address";
            icon = "mdi:web";
            initial = "https://tv.home.lan/";
            max = 255;
          };
          television_browser_text = {
            name = "TV browser text";
            icon = "mdi:keyboard";
            initial = "";
            max = 255;
          };
        };
        input_select.television_browser_step = {
          name = "TV browser step";
          icon = "mdi:cursor-default-click-outline";
          options = [
            "Fine"
            "Aim"
            "Travel"
          ];
          initial = "Aim";
        };
        script = scripts;
        lovelace.dashboards.${dashboardId} = {
          mode = "yaml";
          filename = dashboardFile;
          title = "TV browser";
          icon = "mdi:web";
          show_in_sidebar = true;
          require_admin = true;
        };
      };
    in
    {
      options.services.home-assistant.television-browser = {
        enable = lib.mkEnableOption ''
          the browser of the television (the rooted webOS machine of the
          pairing module home-assistant-television) as a remote in Home
          Assistant: opening a page, pointer, click, scroll, back and text
          entry, through one-shot runs of an input client over the
          television's input socket
        '';

        mediaPlayer = lib.mkOption {
          type = lib.types.str;
          default = "media_player.television";
          description = ''
            The media player of the television's integration: the scripts
            send nothing while it reads off or unavailable, and open, text
            and keys go through it.
          '';
        };

        websocketPort = lib.mkOption {
          type = lib.types.port;
          default = 3001;
          description = ''
            The port of the television's TLS websocket, where the input
            client registers (3001 on webOS).
          '';
        };
      };

      options.services.home-assistant.televisionBrowserScript = lib.mkOption {
        type = lib.types.package;
        internal = true;
        readOnly = true;
        default = inputClient;
        description = ''
          The input client of the browser remote, one run per command.
          Internal: the selftest in flake/parts/checks/selftests.nix runs it
          against a fake television.
        '';
      };

      config = lib.mkIf (ha.enable && cfg.enable) {
        assertions = [
          {
            assertion = television.enable;
            message = ''
              services.home-assistant.television-browser needs
              services.home-assistant.television: it reads the key of Home
              Assistant's pairing record and sends through its media player.
            '';
          }
          {
            assertion = unknownEntities == [ ];
            message = ''
              The dashboard of the television's browser remote names an entity
              this module does not define: ${toString unknownEntities}
            '';
          }
          {
            assertion = unregisteredCards == [ ];
            message = ''
              The dashboard of the television's browser remote names a custom
              card no registered file defines (services.home-assistant.customCards):
              ${toString unregisteredCards}
            '';
          }
          {
            assertion = malformedConditionals dashboard.views == [ ];
            message = ''
              A conditional card of the television's browser remote carries its
              conditions as one object: the page iterates a list, so the card
              shows on no state. Write conditions = [ { ... } ].
            '';
          }
        ];

        services.home-assistant.config = browserConfig;
        # The touchpad card the dashboard names, and the file of the component
        # that defines it, for the config gate's check of the custom cards.
        services.home-assistant.customCards = [
          {
            type = webosPointer.passthru.card;
            file = "${webosPointer}/${webosPointer.passthru.cardFile}";
          }
        ];
        # The three services exist only at run time (shell_command registers
        # one per command); the config gate accepts them by name.
        services.home-assistant.configCheckAllowActions = [
          "shell_command.television_input_move"
          "shell_command.television_input_scroll"
          "shell_command.television_input_click"
        ];

        environment.etc."home-assistant/${dashboardFile}".source = dashboardYaml;
      };
    };
}
