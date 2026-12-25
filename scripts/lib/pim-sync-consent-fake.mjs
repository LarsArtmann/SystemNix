// Fake sign-in pages for the consent driver's synthetic test. Binds two
// loopback addresses: the "remote" pages on 127.0.0.2 (a host the driver does
// not count as the loopback redirect) and the granted page on 127.0.0.1.
import http from "node:http";

const [pagesPort, grantedPort] = process.argv.slice(2).map(Number);
const granted = `http://127.0.0.1:${grantedPort}/`;
const page = (body) =>
  `<!doctype html><html><head><meta charset="utf-8"><title>fake</title></head><body>${body}</body></html>`;
const pages = {
  "/unverified": page(
    "<h1>Google hasn't verified this app</h1><p>You can't access this app because it doesn't comply with Google's OAuth 2.0 policy.</p>" +
      '<a href="#" id="adv" onclick="document.getElementById(\'go\').style.display=\'inline\';return false;">Advanced</a> ' +
      '<a id="go" style="display:none" href="/chooser">Go to pim-sync (unsafe)</a>',
  ),
  "/chooser": page(
    "<h1>Choose an account</h1><p>to continue to pim-sync</p>" +
      '<a role="link" data-identifier="someoneelse@gmail.com" href="/pw">Someone Else someoneelse@gmail.com</a><br>' +
      '<a role="link" data-identifier="lartyhd@gmail.com" href="/consent">Lars lartyhd@gmail.com</a>',
  ),
  "/consent": page(
    "<h1>pim-sync wants access to your Google Account</h1><p>See, edit, download, and permanently fully delete all your Google Contacts</p>" +
      `<button name="deny">Cancel</button> <button id="submit_approve_access" onclick="location.href='${granted}'">Continue</button>`,
  ),
  "/consent-text": page(
    "<h1>pim-sync wants to access your Google Account</h1><p>See, edit, share, and permanently delete all the calendars you can access using Google Calendar</p>" +
      `<button name="cancel">Cancel</button> <div role="button" onclick="location.href='${granted}'">Allow</div>`,
  ),
  "/pw": page(
    '<h1>Verify it\'s you</h1><p>Enter your password</p><input type="password">',
  ),
  "/unknown": page("<h1>Something else entirely</h1><p>No known marker.</p>"),
};

http
  .createServer((req, res) => {
    const body = pages[req.url.split("?")[0]];
    res.writeHead(body ? 200 : 404, {
      "content-type": "text/html; charset=utf-8",
    });
    res.end(body || page("<h1>404</h1>"));
  })
  .listen(pagesPort, "127.0.0.2", () =>
    console.log(`pages listening on 127.0.0.2:${pagesPort}`),
  );
http
  .createServer((req, res) => {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    res.end(page("<h1>Granted.</h1><p>You can return to the terminal.</p>"));
  })
  .listen(grantedPort, "127.0.0.1", () =>
    console.log(`granted listening on 127.0.0.1:${grantedPort}`),
  );
