# 2026-12-19 — Login "Go" does nothing after bawi.org server move

## Investigation

- The "Go" button is the bawi.org login form submit (`#login_submit`), which POSTs to `login.cgi` (form `action=""`). It is not part of the app UI.
- The new server is nginx behind CloudFront. The origin seems to think it runs on plain HTTP. Every URL it generates uses `http://`:
  - `GET /main/news.cgi` (not logged in) → `302 ../main/login.cgi?url=http%3A%2F%2Fwww.bawi.org%2Fmain%2Fnews.cgi`
  - The `last_url` cookie is always `http://www.bawi.org/...`
  - CloudFront redirects `http://` → `https://` (301).
- The app has no ATS exception (`BawiBrowser/Info.plist`), so WKWebView refuses `http://www.bawi.org/...`. This is error -1022.
- `WebView.Coordinator.didFailProvisionalNavigation` calls `webView.reload()` on every error. That reloads the last page that loaded, which is the login page. So a blocked redirect after login looks like "nothing happened". The error is only `print`ed.
- A failed login (dummy credentials) returns 200 with the login page again. Side note: the server then stores the id and password in plain text in the `last_url` cookie. Report this to the site admin.

## Hypothesis (to confirm with a real login)

After a successful login, the server redirects to an `http://` URL. ATS blocks it, and the provisional navigation fails. The blind reload then shows the login page again.

## Plan

1. Add diagnostics: log the error code, the failing URL, and the server redirects, then reproduce with a real login.
2. In `decidePolicyFor`, upgrade `http://*.bawi.org` to `https://` before the `needProcessing` guard.
3. Replace the blind `reload()` in `didFailProvisionalNavigation`: ignore -999, log and show other errors.
4. Optional: ask the site admin to honor `X-Forwarded-Proto` so the origin emits `https://` URLs.

## Step 1 — diagnostics added (in progress)

- The user reports that login also fails in Safari and Chrome, even after clearing cookies. So the cause is probably on the server, not only ATS in the app.
- Temporary logging was added to `BawiBrowser/Views/WebView.swift`. It is marked `DIAG(2026-12-19)` and uses Logger subsystem `BawiBrowser.diag`. It logs:
  - each navigation action
  - each response: status, `Location`, the `bawiuser` header, and cookie names and attributes (no cookie values)
  - server redirects
  - `didFinish`, `didFail` and `didFailProvisionalNavigation`, with the error code and the URL that failed
- Built a Debug build into the scratchpad DerivedData and launched it. Logs are captured with `/usr/bin/log stream` (in zsh, plain `log` is a shell builtin).

## Step 1 — result of the real login attempt

The log shows the full sequence:

```
ACTION   POST https://www.bawi.org/main/login.cgi type=1 (formSubmitted)
RESPONSE 200  https://www.bawi.org/main/login.cgi location=- bawiuser=<id>
DID-FINISH    https://www.bawi.org/main/login.cgi
```

- There was no redirect, no `http://` URL, and no failed navigation. **The ATS/`http://` hypothesis is ruled out** for this symptom.
- The server answered the POST with the login page itself, with status 200. That is how it answers a rejected login.
- WebKit hides `Set-Cookie` headers from the response, so cookie lines are not available from this logging.
- With wrong credentials, the page shows `<div>Incorrect ID/Password.</div>` under the form, and the ID field stays filled. Next: ask the user whether that message appeared. If it did, the server rejected the credentials. If it didn't, the server accepted them but did not start a session.
- Conclusion so far: the problem is on the server (or the account), not in the app. This matches Safari and Chrome failing too.

## Conclusion

- The user confirmed that "Incorrect ID/Password." appeared after a real login. **The new server is rejecting the credentials.** This is an account or server problem. The app works correctly. It matches the same failure in Safari and Chrome.
- Likely causes: the password data was not migrated, or the new server checks passwords differently (hash or encoding). Less likely: the password is longer than 8 characters, and the form's `maxlength=8` cuts it off.
- Next step for the user: contact the site admin (webmaster@bawi.org). No app change is needed for this symptom.
- Cleanup: the diagnostic code in `WebView.swift` was reverted with `git checkout`. The Debug app and the log stream were stopped.
- Follow-up for later (optional): upgrade `http://*.bawi.org` links to `https://` in `decidePolicyFor`, and replace the blind `reload()` in `didFailProvisionalNavigation`.

## New host: beta.bawi.org

- The user said the site moved to `beta.baw.org`. That name doesn't resolve. `beta.bawi.org` does: it runs on CloudFront and nginx, apparently with a new (Django-style) backend.
- Compatibility with the app:
  - Same CGI paths: `main/login.cgi`, `news.cgi`, `logout.cgi`, `note.cgi`, `board/read.cgi`, `write.cgi`, `comment.cgi`.
  - It builds `https://` URLs and sets `Secure` cookies, so the ATS issue goes away.
  - The login form keeps `id="login_id"`/`login_passwd` and `name="id"`/`passwd`, so autofill still works. The submit button is now `들어가기`, not `Go`.
  - New: a `csrfmiddlewaretoken` hidden field and a `csrftoken` cookie (`Domain=.bawi.org`). The web view sends both automatically.
  - New skin (`main/skin/modern`): page scraping for `h1` and `.article` must be re-checked after login.
- Hardcoded host to change: `ContentView.swift:21`, `WebView.swift:101,105`, and `SFSafariWebsiteAccess` in `BawiBrowserSafariExtension/Info.plist`. The `bawi.org` substring check in `WebView.swift` and the `webcredentials:bawi.org` entitlement already cover subdomains. Keychain items are not tied to a host.
- Pre-existing risk: `processCredentials` splits on `=` and indexes `[1]`, so an empty field (`id=`) crashes it. Values are also not percent-decoded.

## Step 1 — switched the host to beta.bawi.org (done, not committed)

- Added `case host = "beta.bawi.org"` and `static func siteURL(_ path:) -> URL` to `BawiBrowserConstants`. The file is compiled into both the app and the extension.
- Replaced the hard-coded URLs with `siteURL(...)`:
  - `ContentView.swift` (start page `main/login.cgi`)
  - `WebView.swift` (Home `main/news.cgi`, Logout `main/logout.cgi`)
- Safari extension `SFSafariWebsiteAccess`: added `beta.bawi.org` and kept `www.bawi.org`. The extension has no extra URL patterns.
- The Debug build succeeded with no new warnings. At launch the app loaded the beta login page:
  - `didFinish: boardTitle = 천년바위` (the beta login page's `h1`)
  - The `login_id` lookup succeeded, so the autofill script runs.
  - The `.article` lookup threw a JavaScript exception. That is expected on the login page.
- Next (Step 2): the user logs in, then we check the board/article title scraping and the form names in the new skin.

## Step 2 — page-structure check, first pass

A temporary `DIAG-PAGE` JavaScript check runs in `didFinish`. It records field names only, never values. The user logged in and visited a board, an article, the write form and the notes page. Findings:

- **Board title: OK.** The first `h1` is `h1.board-head__title` on board, article and write pages. On `news.cgi` it is a hidden `h1` with "대문", which is harmless.
- **Article title: broken.** There is no `.article` element in the new skin, so `articleTitle` will be empty for comments in both the app and the extension. Need a new selector (second pass).
- **Comment form: OK.** It is still named `addcomment`, posts to relative `comment.cgi`, and has the fields `action,aid,bid,p,img,lastcno,body,submit` plus `csrfmiddlewaretoken`.
- **Write form: OK.** It is still named `writeform` and is multipart. It has every required field of `BawiWriteForm` (`bid,p,aid,img,title,body,attach_no,resize,poll,duration`), plus the new `markup` and `csrfmiddlewaretoken`. Decoding ignores the extra keys.
- **Article URLs changed: broken.** Articles now live at `/board/<bid>/<aid>?p=…` instead of `read.cgi?bid=…&aid=…`. This breaks:
  - the app's two-phase article save: `didFinish` looks for the `aid` query item
  - the extension's `url.absoluteString.contains("read.cgi")` check in `SafariExtensionHandler`
- **Notes page:** no check recorded. The address may differ, or the line was dropped.
- `os_log` cut each JSON line at about 1 KB, so the check was rewritten to log one short line per item. The app was restarted with it, which lost the session again.

## Step 2 — second pass

- **Article title:** it is now `h2.post__title` (`id="post-<aid>-title"`). Its text starts with the article number ("519 …"). Checking the inner markup to strip the number.
- **The comment form** on another article had no `lastcno`. The app doesn't use it (`populateCommment` reads only `aid`/`bid`), so this is harmless.
- **Notes:** `main/skin/modern/dialog.js` (public) opens the note screens (`note.cgi`, and `../note/` per site.js) in a `<dialog>` with `<iframe id="bawi-dialog-frame">` instead of `window.open`. The main-frame `didFinish` check never sees it. A form POST from a subframe still reaches `decidePolicyFor`, so capture may still work if the note form posts to `note.cgi`. To confirm, open the note screen through the dialog's "새 탭" link.
- The check was extended (`post__*` and note elements, plus the `.post__title` HTML), the app was rebuilt and restarted, and the session was lost again.

## Step 2 — results (page structure)

- **Article title:** `<h2 class="post__title" id="post-<aid>-title"><a href="/board/<bid>/<aid>?p=…"><span class="post__no">N</span> title</a></h2>`. Fix: take the `.post__title` text without `.post__no`, falling back to `.article` for the old skin.
- **Notes are now a chat UI.** `main/note.cgi` has a GET form with the field `chat` (an ID) to open a conversation. A conversation lives at `note.cgi?chat=<id>`, and its compose form (`form#note-chat-end.chat-compose`) is `POST action="?chat=<id>"` with the fields `csrfmiddlewaretoken, chat, msg`. The old fields `action`/`to` are gone. The page also has a `<template id="note-chat-bubble">`, which suggests the send may go through JavaScript (fetch) instead of a page navigation. If it does, neither the app nor the extension sees it. Not confirmed yet.
  - The app (`populateNote`) and the extension (`SafariExtensionHandler.note(from:)`) both read `to`. With the new form, a note would be saved with an empty recipient. Fix: use `chat` when `to` is missing.
  - The extension matches `document.URL.includes("note.cgi")` and hooks every form, so it would also catch the GET "대화 열기" form. It saves nothing there because `msg` is empty.
- **Pending:** a real test send (a note to self) to see whether the send is a page navigation.

## Step 2 — note send test

The user sent "Test" to themselves from `note.cgi?chat=galley`. The log shows a main-frame page load of `note.cgi?chat` at 13:41:16 local time, the same second as the note's timestamp (03:41:16 KST). So the send is a normal form POST that the app's `decidePolicyFor` can see, not fetch/XHR. No script is needed for notes. Only the recipient field changed.

## Fixes (Step 4 of the plan) — done, not committed

- `BawiBrowserConstants.articleId(from:)`, shared by the app and the extension: reads the `aid` query item (old) or `/board|x|xboard/<bid>/<aid>` (beta).
  - App, `WebView.didFinish`: the two-phase article save uses it.
  - Extension: `findArticleId` uses it, which also removes an `Int(aid)!` crash. The "page is an article" check now accepts `read.cgi` or any URL with an article id.
- Article title: `WebView.Coordinator.articleTitleScript` and the extension's `script.js` read `.post__title` without `.post__no`, falling back to `.article`. Checked in a real WKWebView with the captured markup: beta → "단상5", old → "옛 제목", no title → null.
- Note recipient: `BawiNoteConstant.chat` was added. `populateNote` and the extension's `note(from:)` use `chat` when `to` is missing.
- Credentials: `processCredentials` now uses `BawiBrowserViewModel.decodeFormBody`. It handles empty values, missing `=`, repeated keys, `+` for spaces, and percent-decoding. Empty id/passwd are no longer saved, and the password is no longer logged.
- Tests: 5 new unit tests (article id old/beta/none, siteURL, form decoding). All 8 tests pass.
- The temporary `DIAG` code was removed. The Debug build succeeded and was relaunched for a manual check.
- Not verified live: new-article capture (needs a real post) and the Safari extension (needs the extension enabled in Safari).

## Verification and commit

- The user tested in the app: a new article appeared under the Articles tab and a comment under the Comments tab, both saved from beta.bawi.org. Notes were confirmed earlier.
- Committed on branch `fix/beta-bawi-host`: the code changes, the tests and this work log. Other untracked docs were left alone.
- Still not verified: the Safari extension in Safari.
