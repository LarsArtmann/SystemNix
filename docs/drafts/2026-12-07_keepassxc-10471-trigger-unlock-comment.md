> Some kind of special handling is needed for this.

@varjolintu Here is that code path at the current commits. The first half is two lines in the extension, the second half is the special handling.

Setup: KeePassXC 2.8.0, KeePassXC-Browser 1.10.4.1, Helium 0.22.6.1 (Chromium fork, 158.0.8127.107), Linux.

**What the extension sends today** (keepassxreboot/keepassxc-browser at `develop` 25809b53d86bdd4d99a4b01e42032499d321b98b, 2026-12-05). Both passkey functions call the association test without the flag (`keepassxc-browser/background/keepass.js`):

```js
// background/keepass.js:624  keepass.passkeysRegister, line 626
const taResponse = await keepass.testAssociation(tab, [ false ]);
// background/keepass.js:660  keepass.passkeysGet, line 662
const taResponse = await keepass.testAssociation(tab, [ false ]);
```

`testAssociation` takes `[ enableTimeout = false, triggerUnlock = false ]` (lines 271-272) and passes both to `getDatabaseHash`, which forwards `triggerUnlock` to `keepassClient.buildRequest` (lines 337 and 354-360). `buildRequest` only sets the field when it is true (`background/client.js:243-245`):

```js
if (triggerUnlock) {
    request.triggerUnlock = 'true';
}
```

The precedent in the same file is `keepass.retrieveCredentials` (`get-logins`), lines 126-127:

```js
const [ url, submiturl, triggerUnlock = false, httpAuth = false ] = args;
const taResponse = await keepass.testAssociation(tab, [ false, triggerUnlock ]);
```

`keepass.associate` sets the flag on its own message (line 248). `passkeysGet`, `passkeysRegister`, `getTotp` (line 574), `getDatabaseGroups` (line 492) and `createNewGroup` (line 532) pass `[ false ]`.

**What KeePassXC does while the database is locked** (2.8.0, commit 1c2f23ef5914c0f442a00533def1689857afb5a7; lines 64-71 are unchanged on `develop` 2bc4c186808a877226d3ec5bc1ed247d0dccc70e):

```cpp
// src/browser/BrowserAction.cpp:53-57
bool triggerUnlock = false;
const auto trigger = json.value("triggerUnlock").toString();
if (!trigger.isEmpty() && trigger.compare(TRUE_STR) == 0) {
    triggerUnlock = true;
}

// src/browser/BrowserAction.cpp:64-71
if (action.compare(BROWSER_REQUEST_CHANGE_PUBLIC_KEYS) != 0 && action.compare(BROWSER_REQUEST_REQUEST_AUTOTYPE) != 0
    && !browserService()->isDatabaseOpened()) {
    if (m_clientPublicKey.isEmpty()) {
        return getErrorReply(action, ERROR_KEEPASS_CLIENT_PUBLIC_KEY_NOT_RECEIVED);
    } else if (!browserService()->openDatabase(triggerUnlock)) {
        return getErrorReply(action, ERROR_KEEPASS_DATABASE_NOT_OPENED);
    }
}
```

`openDatabase` only emits the unlock request and still returns false for a locked database (`src/browser/BrowserService.cpp:121-138`, quote from lines 131-137; line 123 returns false without any prompt when the browser setting `Browser/UnlockDatabase` is off, default on at `src/core/Config.cpp:173`):

```cpp
if (triggerUnlock && !m_bringToFrontRequested) {
    m_bringToFrontRequested = true;
    updateWindowState();
    emit requestUnlock();
}

return false;
```

So the request that triggers the unlock dialog is answered with `ERROR_KEEPASS_DATABASE_NOT_OPENED` right away. On the extension side `getDatabaseHash` then sets `keepass.isDatabaseClosed = true` (lines 390-394 and 400-409), `testAssociation` returns false (line 277), and `passkeysGet` and `passkeysRegister` return `null` (lines 663-666 and 627-630).

**What the page sees then** (`content/passkeys-inject.js`, byte-identical between tag 1.10.4.1 and `develop` 25809b5):

```js
// lines 71-72
// `null` - Any error not related to passkeys (no connection to KPXC, database not opened, unknown error, etc.)
const errorCode = ret === null ? PASSKEYS_REQUEST_CANCELED : ret?.response?.errorCode;
```

The toast says "Passkeys request canceled." (notification at line 80, code 22) although nothing was canceled. `sendPasskeysResponse` adds `fallback: kpxcPasskeysUtils?.passkeysFallback` (`content/passkeys-utils.js:43-47`), and with the default `passkeysFallback: true` (`background/page.js:33`) `content/passkeys.js` calls the browser's original `navigator.credentials.get` (lines 304-310, `create` at 280-286). With the default idle lock of 900 s (`src/core/Config.cpp:151-152`) that is the normal state after a break. keepassxc-browser#3174 reports this exact toast with 2.8.0 and 1.10.4.1.

**Proposed change**, extension side:

1. `keepass.passkeysRegister` (line 626) and `keepass.passkeysGet` (line 662) call `keepass.testAssociation(tab, [ false, true ])`, same as `retrieveCredentials`. The `get-databasehash` request then carries `triggerUnlock: 'true'` and KeePassXC raises its window and emits `requestUnlock()`.
2. Because KeePassXC still answers that request with the error, both functions then wait for the unlock before sending `passkeys-get` or `passkeys-register`. KeePassXC broadcasts `database-unlocked` on unlock (`src/browser/BrowserService.cpp:1738-1750`) and the background script already receives it (`background/client.js:424-429`, which calls `keepass.updateDatabase`). One way: re-run the association test when that message arrives, bounded by the lifetime timer the content script starts with `publicKey.timeout` (`content/passkeys-inject.js:65`), and return `null` on cancel or timeout so the existing fallback logic applies.
3. Report the locked case as `kpErrors.DATABASE_NOT_OPENED` (`background/client.js:14`) instead of code 22, so the toast names the real state.

**Expected behavior**: with step 1 only, the KeePassXC unlock dialog opens and the browser's own passkey dialog opens next to it, because the passkey request was already answered. That is the situation described in the first comment of this issue. With steps 1 and 2: unlock dialog, after unlock the passkey selection, then the assertion. On cancel or timeout the request ends the way a canceled request ends today.

**Not tested**: I did not run a passkey ceremony against a locked database while writing this. Everything above is read from the sources at the named commits, plus byte comparisons of the installed 1.10.4.1 files against tag 1.10.4.1 and `develop` 25809b5 (installed `keepass.js` differs from `develop` in one unrelated line, `MAX_RELATED_ORIGIN_LABELS` at line 30; `background/page.js` differs too, its line is cited at `develop`). Step 2 is a design sketch, nothing is implemented. Assembled with Crush from the sources at the commits named above.
