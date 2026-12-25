#!/usr/bin/env node
// Headless consent driver for pim-sync: one browser over the DevTools pipe
// (no debugging port), commands one per line on stdin. Every URL printed has
// its query string cut; nothing here reads or prints a cookie or token value.
//
//   node scripts/lib/pim-sync-consent-driver.mjs --browser <binary> --profile <dir> [--idle-ms N]
//
// Commands (tab separated):
//   AUTO <email> <url file>   drive one consent URL to its loopback redirect
//   RESUME                    run AUTO again with the last email and URL file
//   ACCOUNTS                  list the Google accounts signed in to this browser (read only)
//   TEXT [N]                  print at most N characters of the page text
//   INFO                      print host, path and title
//   NAV <url>                 navigate (its query string is never printed)
//   CLICK <index>             real mouse click on clickable number N
//   CLICKTEXT <text>          real mouse click on the first clickable whose text contains it
//   EVAL <js>                 evaluate in the page
//   QUIT                      close the browser and exit
//
// Answers: RESULT OK <email>, RESULT ABORT <reason> (the grant cannot be
// finished from here), NEED-HELP <reason> (an unknown page: diagnostics
// follow, the browser stays open for manual commands).
import { spawn } from "node:child_process";
import fs from "node:fs";
import readline from "node:readline";

const argv = process.argv.slice(2);
function opt(name, dflt) {
  const i = argv.indexOf(`--${name}`);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : dflt;
}
const browser = opt("browser");
const profile = opt("profile");
const idleMs = Number(opt("idle-ms", "900000"));
const startOrigin = opt("start-origin", "https://accounts.google.com/");
if (!browser || !profile) {
  console.error(
    "usage: pim-sync-consent-driver.mjs --browser <binary> --profile <dir> [--idle-ms N] [--start-origin <url prefix>]",
  );
  process.exit(2);
}

const clock = () => new Date().toISOString().slice(11, 23);
const out = (line) => process.stdout.write(`${line}\n`);
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const redactUrl = (u) => String(u || "").replace(/\?.*$/, "?…");

const home = `${profile}-home`;
const tmp = `${profile}-tmp`;
fs.mkdirSync(home, { recursive: true, mode: 0o700 });
fs.mkdirSync(tmp, { recursive: true, mode: 0o700 });

const stderrTail = [];
const child = spawn(
  browser,
  [
    "--headless=new",
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-extensions",
    "--disable-sync",
    "--disable-component-update",
    "--disable-default-apps",
    "--disable-breakpad",
    "--password-store=basic",
    `--user-data-dir=${profile}`,
    "--remote-debugging-pipe",
    "--window-size=1280,1800",
    "--lang=en-US",
    "about:blank",
  ],
  {
    stdio: ["ignore", "ignore", "pipe", "pipe", "pipe"],
    env: {
      HOME: home,
      TMPDIR: tmp,
      PATH: "/run/current-system/sw/bin:/usr/bin:/bin",
      LANG: "C.UTF-8",
      ...(process.env.LD_LIBRARY_PATH
        ? { LD_LIBRARY_PATH: process.env.LD_LIBRARY_PATH }
        : {}),
    },
  },
);
child.stderr.setEncoding("utf8");
child.stderr.on("data", (d) => {
  for (const line of d.split("\n")) {
    if (line.trim()) {
      stderrTail.push(line.slice(0, 200));
      if (stderrTail.length > 15) stderrTail.shift();
    }
  }
});
child.on("exit", (code, signal) => {
  out(`BROWSER-EXIT code=${code} signal=${signal ?? ""}`);
  process.exit(code === 0 ? 0 : 1);
});

let nextId = 0;
const pending = new Map();
let pipeBuffer = "";
function send(method, params = {}, sessionId) {
  const id = ++nextId;
  const message = { id, method, params };
  if (sessionId) message.sessionId = sessionId;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error(`${method}: no answer in 30 s`));
    }, 30000);
    pending.set(id, {
      method,
      resolve: (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      reject: (error) => {
        clearTimeout(timer);
        reject(error);
      },
    });
    child.stdio[3].write(`${JSON.stringify(message)}\0`);
  });
}
child.stdio[4].setEncoding("utf8");
child.stdio[4].on("data", (chunk) => {
  pipeBuffer += chunk;
  let cut;
  while ((cut = pipeBuffer.indexOf("\0")) >= 0) {
    const raw = pipeBuffer.slice(0, cut);
    pipeBuffer = pipeBuffer.slice(cut + 1);
    if (!raw.trim()) continue;
    let message;
    try {
      message = JSON.parse(raw);
    } catch {
      continue;
    }
    if (message.id !== undefined && pending.has(message.id)) {
      const entry = pending.get(message.id);
      pending.delete(message.id);
      if (message.error)
        entry.reject(new Error(`${entry.method}: ${message.error.message}`));
      else entry.resolve(message.result);
    }
  }
});
child.stdio[4].on("end", () => {
  for (const entry of pending.values())
    entry.reject(new Error("devtools pipe closed"));
  pending.clear();
});
child.stdio[3].on("error", () => {});

let sid = null;

async function evaluate(expression) {
  const result = await send(
    "Runtime.evaluate",
    { expression, returnByValue: true, awaitPromise: true },
    sid,
  );
  if (result.exceptionDetails) {
    throw new Error(
      `page JS error: ${result.exceptionDetails.text || "unknown"}`,
    );
  }
  return result.result ? result.result.value : undefined;
}

const SNAP = `(() => {
  const vis = (e) => !!(e.offsetWidth || e.offsetHeight || e.getClientRects().length);
  const norm = (t) => (t || '').replace(/\\s+/g, ' ').trim();
  const selector = 'a,button,[role="button"],[role="link"],li,[data-identifier],input[type="submit"]';
  const clickables = [...document.querySelectorAll(selector)].filter(vis).slice(0, 120).map((e, i) => ({
    i,
    tag: e.tagName,
    role: e.getAttribute('role') || '',
    id: e.id || '',
    ident: e.getAttribute('data-identifier') || '',
    name: e.getAttribute('name') || '',
    text: norm(e.innerText).slice(0, 100),
  }));
  return {
    host: location.hostname,
    path: location.pathname,
    title: document.title || '',
    text: ((document.body && document.body.innerText) || '').slice(0, 5000),
    password: !!document.querySelector('input[type="password"]'),
    clickables,
  };
})()`;

async function snap() {
  try {
    const value = await evaluate(SNAP);
    return value && typeof value === "object" ? value : null;
  } catch {
    return null;
  }
}

const isLoopback = (s) =>
  s.host === "127.0.0.1" || s.host === "localhost" || s.host === "[::1]";

const APPROVE = new Set([
  "Allow",
  "Continue",
  "Allow all",
  "Approve",
  "Zulassen",
  "Alle zulassen",
  "Fortfahren",
  "Erlauben",
]);
const CONSENT_TEXT =
  /wants (access|to access)|möchte|will auf|Zugriff auf|access to your Google|can access|Wählen Sie aus/i;
const BLOCKED_TEXT =
  /Access blocked|Zugriff blockiert|admin has not approved|didn't approve this app|Access denied|not allowed to access/i;

function classify(s, email) {
  if (s.password)
    return {
      kind: "ABORT",
      reason: "a password page: the sign-in session was not accepted",
    };
  if (BLOCKED_TEXT.test(s.text) && !CONSENT_TEXT.test(s.text)) {
    return { kind: "ABORT", reason: "Google blocks the app for this account" };
  }
  const go = s.clickables.find(
    (c) =>
      /^(Go to |Weiter zu )/i.test(c.text) ||
      /\((unsafe|unsicher)\)/i.test(c.text),
  );
  if (go)
    return { kind: "click", index: go.i, why: "unverified-app continue link" };
  const advanced = s.clickables.find((c) =>
    /^(Advanced|Erweitert)$/i.test(c.text),
  );
  if (
    advanced &&
    /hasn't verified|has not verified|nicht bestätigt|nicht verifiziert/i.test(
      s.text,
    )
  ) {
    return {
      kind: "click",
      index: advanced.i,
      why: "unverified-app advanced link",
    };
  }
  const byIdentifier = s.clickables.filter((c) => c.ident === email);
  const byText = s.clickables
    .filter((c) => c.text.includes(email) && c.text.length <= email.length + 60)
    .sort((a, b) => a.text.length - b.text.length);
  const account = byIdentifier[0] || byText[0];
  if (account) return { kind: "click", index: account.i, why: "account row" };
  const chooser =
    /accountchooser/i.test(s.path) ||
    /Choose an account|Konto auswählen|Wählen Sie ein Konto/i.test(s.text);
  // A chooser without a row for this account is not read as a refusal: the
  // rows render late, and a chooser that really lacks the account ends at the
  // unknown-page help with its text.
  if (chooser) return null;
  const approve = s.clickables.find(
    (c) => c.id === "submit_approve_access" || c.name === "approve",
  );
  if (approve)
    return { kind: "click", index: approve.i, why: "approve button" };
  if (CONSENT_TEXT.test(s.text)) {
    const button = s.clickables.find(
      (c) => (c.tag === "BUTTON" || c.role === "button") && APPROVE.has(c.text),
    );
    if (button)
      return { kind: "click", index: button.i, why: "approve button by text" };
  }
  return null;
}

async function clickIndex(index) {
  const rect = await evaluate(`(() => {
    const vis = (e) => !!(e.offsetWidth || e.offsetHeight || e.getClientRects().length);
    const selector = 'a,button,[role="button"],[role="link"],li,[data-identifier],input[type="submit"]';
    const e = [...document.querySelectorAll(selector)].filter(vis).slice(0, 120)[${Number(index)}];
    if (!e) return null;
    e.scrollIntoView({ block: 'center', inline: 'center' });
    const r = e.getBoundingClientRect();
    return { x: r.left + r.width / 2, y: r.top + r.height / 2, w: r.width, h: r.height, text: (e.innerText || '').replace(/\\s+/g, ' ').trim().slice(0, 80) };
  })()`);
  if (!rect) throw new Error(`no clickable number ${index}`);
  if (rect.w < 1 || rect.h < 1)
    throw new Error(`clickable number ${index} ("${rect.text}") has no area`);
  await sleep(250);
  const at = { x: Math.round(rect.x), y: Math.round(rect.y) };
  await send("Input.dispatchMouseEvent", { type: "mouseMoved", ...at }, sid);
  await send(
    "Input.dispatchMouseEvent",
    { type: "mousePressed", ...at, button: "left", clickCount: 1 },
    sid,
  );
  await send(
    "Input.dispatchMouseEvent",
    { type: "mouseReleased", ...at, button: "left", clickCount: 1 },
    sid,
  );
  return rect.text;
}

function fingerprint(s) {
  return `${s.host}|${s.path}|${s.text.slice(0, 600)}|${s.clickables.map((c) => c.text).join("\u0001")}`;
}

async function currentUrl() {
  try {
    return String(await evaluate("location.href"));
  } catch {
    return "";
  }
}

// Navigates and returns once the NEW document has committed and finished
// loading. On about:blank the ready state is already complete before anything
// starts, so the old document's state says nothing: a navigation that has not
// committed after a few seconds is sent again (three tries in all).
async function navigate(url) {
  let wanted = url;
  try {
    const parsed = new URL(url);
    wanted = `${parsed.protocol}//${parsed.host}${parsed.pathname}`;
  } catch {
    // not a full URL: compare on the raw text
  }
  for (let attempt = 1; attempt <= 3; attempt++) {
    const before = await currentUrl();
    await send("Page.navigate", { url }, sid);
    let committed = false;
    for (let i = 0; i < 60; i++) {
      await sleep(500);
      const now = await currentUrl();
      let ready = false;
      try {
        ready = (await evaluate("document.readyState")) === "complete";
      } catch {
        // between two documents
      }
      const arrived =
        now !== "" &&
        now !== "about:blank" &&
        (now !== before || now.startsWith(wanted));
      if (arrived && ready) {
        committed = true;
        break;
      }
      if (i === 15) break; // eight seconds without a commit: send it again
    }
    if (committed) {
      await sleep(1000);
      return;
    }
    out(
      `[nav] attempt ${attempt}: ${url.slice(0, 60).replace(/[?#].*/, "")} did not commit`,
    );
  }
}

async function auto(email, urlFile) {
  const url = fs.readFileSync(urlFile, "utf8").trim();
  if (!url.startsWith(startOrigin)) {
    return {
      kind: "ABORT",
      reason: `the consent URL does not start with ${startOrigin}`,
    };
  }
  await navigate(url);
  const deadline = Date.now() + 180000;
  let unknown = 0;
  let s = null;
  while (Date.now() < deadline) {
    await sleep(800);
    s = await snap();
    if (!s || !s.text.trim()) continue;
    out(
      `[page] ${clock()} ${s.host}${s.path} ready=${await evaluate("document.readyState").catch(() => "?")} title="${s.title.slice(0, 80)}"`,
    );
    if (isLoopback(s)) {
      if (/Granted|already granted|erfolgreich/i.test(s.text))
        return { kind: "OK", s };
      return {
        kind: "ABORT",
        reason: "the loopback redirect did not say Granted",
        s,
      };
    }
    const action = classify(s, email);
    if (!action) {
      unknown += 1;
      if (unknown >= 10) return { kind: "HELP", reason: "an unknown page", s };
      continue;
    }
    if (action.kind === "ABORT")
      return { kind: "ABORT", reason: action.reason, s };
    unknown = 0;
    const before = fingerprint(s);
    let clicked;
    try {
      clicked = await clickIndex(action.index);
    } catch (error) {
      return { kind: "HELP", reason: `click failed: ${error.message}`, s };
    }
    out(`[act] ${clock()} click ${action.why} #${action.index} ("${clicked}")`);
    for (let i = 0; i < 40; i++) {
      await sleep(500);
      const now = await snap();
      let ready = false;
      try {
        ready = (await evaluate("document.readyState")) === "complete";
      } catch {
        // between two documents
      }
      if (now && ready && fingerprint(now) !== before) {
        out(
          `[wait] ${clock()} page changed after ${((i + 1) * 0.5).toFixed(1)} s`,
        );
        break;
      }
    }
    await sleep(1000);
  }
  return {
    kind: "HELP",
    reason: "180 s passed without the loopback redirect",
    s,
  };
}

function diagnostics(s) {
  if (!s) {
    out("[diag] no page snapshot");
    return;
  }
  out(
    `[diag] url ${s.host}${redactUrl(s.path)} title="${s.title.slice(0, 120)}"`,
  );
  const text = s.text.replace(/\n{2,}/g, "\n").slice(0, 2500);
  out(`[diag] text:\n${text}`);
  out("[diag] clickables:");
  for (const c of s.clickables) {
    out(
      `  [${c.i}] ${c.tag} role=${c.role} id=${c.id} ident=${c.ident} name=${c.name} text="${c.text}"`,
    );
  }
  const noise = stderrTail.filter((line) => !NOISE.test(line));
  if (noise.length) out(`[diag] browser stderr tail:\n${noise.join("\n")}`);
}

function report(result, email) {
  if (result.kind === "OK") {
    out(`RESULT OK ${email}`);
    return;
  }
  if (result.kind === "HELP") {
    out(`NEED-HELP ${result.reason}`);
  } else {
    out(`RESULT ABORT ${result.reason}`);
  }
  diagnostics(result.s);
}

async function shutdown() {
  try {
    await send("Browser.close");
  } catch {
    // already gone
  }
  for (
    let i = 0;
    i < 40 && child.exitCode === null && child.signalCode === null;
    i++
  )
    await sleep(250);
  if (child.exitCode === null && child.signalCode === null)
    child.kill("SIGKILL");
}

let idleTimer;
function touch() {
  clearTimeout(idleTimer);
  idleTimer = setTimeout(() => {
    out("IDLE-EXIT");
    shutdown().finally(() => process.exit(0));
  }, idleMs);
}

let last = null;
let chain = Promise.resolve();
const lines = readline.createInterface({
  input: process.stdin,
  crlfDelay: Infinity,
});
lines.on("line", (line) => {
  if (!line.trim()) return;
  touch();
  chain = chain
    .then(() => ready)
    .then(async () => {
      const tab = line.indexOf("\t");
      const command = (tab >= 0 ? line.slice(0, tab) : line).trim();
      const rest = tab >= 0 ? line.slice(tab + 1) : "";
      try {
        switch (command) {
          case "AUTO": {
            const [email, urlFile] = rest.split("\t");
            last = { email, urlFile };
            const result = await auto(email, urlFile);
            touch();
            report(result, email);
            break;
          }
          case "RESUME": {
            if (!last) throw new Error("nothing to resume");
            const result = await auto(last.email, last.urlFile);
            touch();
            report(result, last.email);
            break;
          }
          case "ACCOUNTS": {
            // Two read-only pages: the chooser lists every account this browser
            // holds a session for (its rows carry no identifier attribute, the
            // addresses are read from the page text), the account page names the
            // one it opens on.
            const bodyText = () =>
              evaluate('document.body ? document.body.innerText : ""').catch(
                () => "",
              );
            const addresses = (text) =>
              new Set(
                String(text).match(/[\w.+-]+@[\w.-]+\.[a-z]{2,}/gi) || [],
              );
            const accounts = new Set();
            await navigate(
              "https://accounts.google.com/AccountChooser?continue=https%3A%2F%2Fmyaccount.google.com%2F&hl=en",
            );
            let text = "";
            for (let i = 0; i < 30 && addresses(text).size === 0; i++) {
              text = await bodyText();
              await sleep(500);
            }
            const where = await evaluate(
              "location.hostname + location.pathname",
            ).catch(() => "?");
            for (const address of addresses(text)) accounts.add(address);
            out(
              `[chooser-page] ${addresses(text).size} address(es) at ${where}`,
            );
            await navigate("https://myaccount.google.com/?hl=en");
            text = "";
            for (let i = 0; i < 30 && addresses(text).size === 0; i++) {
              text = await bodyText();
              await sleep(500);
            }
            const seen = [...addresses(text)].slice(0, 2);
            out(
              `[account-page] ${seen.length ? seen.join(", ") : "no address on the account page"}`,
            );
            const list = [...accounts];
            out(
              list.length
                ? list.map((e) => `[accounts] ${e}`).join("\n")
                : "[accounts] none: the chooser lists no signed-in account",
            );
            break;
          }
          case "NAV": {
            await navigate(rest);
            const s = await snap();
            out(
              s
                ? `${s.host}${redactUrl(s.path)} ready=${await evaluate("document.readyState").catch(() => "?")} title="${s.title.slice(0, 100)}"`
                : "no page",
            );
            break;
          }
          case "TEXT": {
            const s = await snap();
            const limit = Number(rest) || 4000;
            out(s ? s.text.slice(0, limit) : "no page");
            break;
          }
          case "INFO": {
            const s = await snap();
            out(
              s
                ? `${s.host}${redactUrl(s.path)} title="${s.title}"`
                : "no page",
            );
            break;
          }
          case "CLICK": {
            out(`clicked: "${await clickIndex(Number(rest))}"`);
            break;
          }
          case "CLICKTEXT": {
            const s = await snap();
            const match = s && s.clickables.find((c) => c.text.includes(rest));
            if (!match) throw new Error(`no clickable containing "${rest}"`);
            out(`clicked [${match.i}]: "${await clickIndex(match.i)}"`);
            break;
          }
          case "EVAL": {
            out(JSON.stringify(await evaluate(rest)));
            break;
          }
          case "QUIT": {
            await shutdown();
            process.exit(0);
            break;
          }
          default:
            out(`DRIVER-ERROR unknown command ${command}`);
        }
      } catch (error) {
        out(`DRIVER-ERROR ${error.message}`);
      }
    });
});
lines.on("close", () => {
  chain
    .then(() => {
      out("STDIN-CLOSED");
      return shutdown();
    })
    .finally(() => process.exit(0));
});

const NOISE = /dbus|GLib-GIO|g_settings_schema|Floss|bluez|gvdb|object_proxy/i;
const ready = (async () => {
  for (let i = 0; i < 80; i++) {
    try {
      const { targetInfos } = await send("Target.getTargets");
      const page = targetInfos.find((t) => t.type === "page");
      if (page) {
        const attached = await send("Target.attachToTarget", {
          targetId: page.targetId,
          flatten: true,
        });
        sid = attached.sessionId;
        await send("Page.enable", {}, sid);
        await send("Runtime.enable", {}, sid);
        out(`READY pid=${child.pid}`);
        return true;
      }
    } catch {
      // the browser is still starting
    }
    await sleep(250);
  }
  throw new Error("no page target after 20 s");
})();
ready.catch(async () => {
  diagnostics(null);
  await shutdown();
  process.exit(1);
});
