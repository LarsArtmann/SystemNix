#!/usr/bin/env python3
"""Reads what the television's browser shows through its debugging port, forwarded to this host.

Usage: read-page.py <port> text            prints the text of the first page
       read-page.py <port> shot <file.jpg> writes a JPEG of what the first page shows
"""

import base64
import json
import sys
import urllib.request

import websocket


def pages(port):
    with urllib.request.urlopen(
        f"http://127.0.0.1:{port}/json/list", timeout=10
    ) as response:
        return [
            target for target in json.load(response) if target.get("type") == "page"
        ]


def call(connection, identifier, method, params):
    connection.send(json.dumps({"id": identifier, "method": method, "params": params}))
    while True:
        message = json.loads(connection.recv())
        if message.get("id") == identifier:
            if "error" in message:
                raise SystemExit(f"{method} answered: {json.dumps(message['error'])}")
            return message.get("result", {})


def main():
    if len(sys.argv) < 3 or sys.argv[2] not in ("text", "shot"):
        raise SystemExit(__doc__)
    port, mode = sys.argv[1], sys.argv[2]
    # The port answers nothing until the browser runs: its listener is the browser's own.
    try:
        open_pages = pages(port)
    except OSError as error:
        raise SystemExit(
            f"nothing answers on 127.0.0.1:{port}: the browser of the set is not running ({error})"
        )
    if not open_pages:
        raise SystemExit("the browser of the set shows no page")
    page = open_pages[0]
    # The protocol refuses a connection that carries an Origin header.
    connection = websocket.create_connection(
        page["webSocketDebuggerUrl"], timeout=30, suppress_origin=True
    )
    if mode == "text":
        result = call(
            connection,
            1,
            "Runtime.evaluate",
            {
                "expression": "document.body ? document.body.innerText : ''",
                "returnByValue": True,
            },
        )
        sys.stdout.write(f"{result.get('result', {}).get('value', '')}\n")
    else:
        if len(sys.argv) != 4:
            raise SystemExit(__doc__)
        picture = call(
            connection, 1, "Page.captureScreenshot", {"format": "jpeg", "quality": 70}
        )
        data = base64.b64decode(picture["data"])
        with open(sys.argv[3], "wb") as handle:
            handle.write(data)
        sys.stdout.write(
            f"{page.get('url', '')} as {len(data)} bytes into {sys.argv[3]}\n"
        )
    connection.close()


main()
