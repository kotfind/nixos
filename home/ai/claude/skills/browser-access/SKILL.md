---
name: browser-access
description: >
  Fetch pages that reject plain HTTP clients or detect headless browsers
  (JS challenges, Qrator 401/403) by running real Firefox inside Xvfb.
---

# Browser Access via Firefox in Xvfb

Use this when `xh`/`curl` gets a 401/403 JS challenge or a bot block,
and a fresh headless Firefox/geckodriver session is also blocked.

## How it works

- Real Firefox on a virtual X display (Xvfb) passes typical JS challenges.
  Plain HTTP clients and fresh headless/WebDriver profiles are often detected.

- After the real Firefox passes the challenge, the cookies live in its
  profile directory. Copy that profile, add a user agent override, and start
  geckodriver in headless mode with the copied profile. It reuses the
  challenge cookies and lets you drive the page with JavaScript/DOM calls.

- Challenge cookies expire (Qrator cookies were valid for about 5 minutes).
  If WebDriver starts getting 401/403 again, rerun the real Firefox warmup.

- Geckodriver sessions report `navigator.webdriver` as `true`. This skill
  does not try to hide it.

## Prerequisites

- `firefox`, `Xvfb`, `xclip`, `xdotool`, and `geckodriver` are on `PATH`.
- Always use temporary profiles and logs under `/tmp`.
- The paths (`/tmp/claude-firefox-*`, `/tmp/browser-access-*`) and URLs
  (`https://example.com/page`) used in the examples are placeholders. Use
  unique paths per session so multiple sessions running at once do not
  interfere with each other.

## Pick free display and ports

Another Xvfb, Firefox, or geckodriver instance may already be running (for
example the user's browser or an earlier session). Do not reuse its display
or ports. Pick any free X display number and free TCP port for the WebDriver
HTTP server, and use them in place of `<DISPLAY_NUM>` and `<HTTP_PORT>` in
the examples below.

## Long-running processes

When using the Bash tool, start Xvfb, Firefox, and geckodriver with the tool's
background mode (`run_in_background: true`) and stop them with TaskStop or by
killing their PIDs when done. `nohup ... &` and `setsid ... &` inside a normal
Bash call still keep the call waiting until it times out.

## Method A: Xvfb + real Firefox + clipboard

Start a virtual display on the chosen free display (background task):

```bash
Xvfb ":<DISPLAY_NUM>" -screen 0 1920x1080x24 >/tmp/browser-access-xvfb.log 2>&1
```

Create the warm profile directory and start a separate Firefox instance
(background task), then wait for it to load:

```bash
mkdir -p -m 700 /tmp/claude-firefox-warm
DISPLAY=":<DISPLAY_NUM>" firefox --no-remote --profile /tmp/claude-firefox-warm \
  --new-window 'https://example.com/page' >/tmp/browser-access-firefox.log 2>&1
```

```bash
sleep 12
```

Extract rendered page text via clipboard:

```bash
export DISPLAY=":<DISPLAY_NUM>"
xdotool key ctrl+a
sleep 0.3
xdotool key ctrl+c
sleep 0.8
xclip -o -selection clipboard > /tmp/browser-access-page.txt
```

Navigate to another URL in the same window:

```bash
export DISPLAY=":<DISPLAY_NUM>"
xdotool key ctrl+l
sleep 0.3
xdotool type --delay 5 'https://example.com/next'
xdotool key Return
sleep 9
```

Notes:
- Type only ASCII URLs. URL-encode non-ASCII search queries.
- `xdotool search --onlyvisible --name '...'` can locate the window if needed.
- This method is enough for simple page text extraction.

## Method B: geckodriver WebDriver with warmed profile

1. Warm up the profile with Method A and keep the target site loaded once.

2. Copy the profile and add the user agent override:

```bash
rm -rf /tmp/claude-firefox-webdriver
cp -a /tmp/claude-firefox-warm /tmp/claude-firefox-webdriver
chmod 700 /tmp/claude-firefox-webdriver
cat >> /tmp/claude-firefox-webdriver/user.js <<'EOF'
user_pref("general.useragent.override", "Mozilla/5.0 (X11; Linux x86_64; rv:160.0) Gecko/20100101 Firefox/160.0");
EOF
```

Match the Firefox version in the user agent to `firefox --version`.

3. Start geckodriver as a background task, on the chosen free HTTP port:

```bash
geckodriver --port <HTTP_PORT> --host 127.0.0.1 >/tmp/browser-access-geckodriver.log 2>&1
```

Check it is ready:

```bash
xh -b GET --timeout=3 "http://127.0.0.1:<HTTP_PORT>/status"
```

4. Save this as `/tmp/claude-firefox-drive.py` and run it (no selenium
   needed):

```bash
python3 -I /tmp/claude-firefox-drive.py
```

```python
import json, shutil, time, urllib.request

BASE = "http://127.0.0.1:<HTTP_PORT>"
PROFILE = "/tmp/claude-firefox-webdriver"

def req(method, path, data=None):
    body = None if data is None else json.dumps(data).encode()
    r = urllib.request.Request(BASE + path, data=body, method=method)
    r.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(r, timeout=120) as resp:
        return json.loads(resp.read())

def js(sid, script, *args):
    return req("POST", f"/session/{sid}/execute/sync",
               {"script": script, "args": list(args)})["value"]

new = req("POST", "/session", {
    "capabilities": {"alwaysMatch": {
        "browserName": "firefox",
        "moz:firefoxOptions": {
            "args": ["-headless", "-profile", PROFILE],
            "binary": shutil.which("firefox"),
        },
    }}
})["value"]
sid = new["sessionId"]

try:
    req("POST", f"/session/{sid}/url", {"url": "https://example.com/page"})
    time.sleep(10)
    text = js(sid, "return document.body.innerText")
    print(text[:1000])
finally:
    req("DELETE", f"/session/{sid}")
```

Useful JS calls:
- `return document.body.innerText`

- click all "load more" buttons and scroll before extracting:

```javascript
window.scrollTo(0, document.body.scrollHeight);
document.querySelectorAll('button').forEach(b => {
  if (b.innerText.toLowerCase().includes('load more')) b.click();
});
```

Replace `'load more'` with the site's actual button label prefix.

## Cleanup

- Stop background tasks (TaskStop) or processes by explicit PID. Do not use
  `pkill -f` patterns that match the current shell command line (for example
  `pkill -f Xvfb`), or you may kill your own command.

- Do not kill the user's normal Firefox. Temp instances use
  `--profile /tmp/claude-firefox-...`; find their PIDs with `pgrep -a firefox`.

- Remove temp files:

```bash
rm -rf /tmp/claude-firefox-warm /tmp/claude-firefox-webdriver \
  /tmp/claude-firefox-drive.py \
  /tmp/browser-access-xvfb.log /tmp/browser-access-firefox.log \
  /tmp/browser-access-geckodriver.log /tmp/browser-access-page.txt
```

- Keep `/tmp` profiles private (`chmod 700`) if they contain session cookies.
