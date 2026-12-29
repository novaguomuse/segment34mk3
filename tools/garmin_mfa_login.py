#!/usr/bin/env python3
"""Garmin Connect IQ SDK Manager login with email/SMS security code.

Credentials come from GARMIN_USERNAME / GARMIN_PASSWORD environment
variables (GitHub secrets in CI). If Garmin asks for a security code,
the code is read by polling the GARMIN_MFA_CODE repository variable,
which is set out of band while this script waits. The resulting token
is written where connect-iq-sdk-manager-cli expects it, so its sdk and
device commands can run without their own login step.
"""
import http.cookiejar
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from html.parser import HTMLParser
from pathlib import Path

LOGIN_URL = (
    "https://sso.garmin.com/sso/signin"
    "?service=https%3A%2F%2Fsso.garmin.com%2Fsso%2Fembed"
    "&clientId=ConnectIqSdkManager"
)
MFA_URL = (
    "https://sso.garmin.com/sso/verifyMFA/loginEnterMfaCode"
    "?service=https%3A%2F%2Fsso.garmin.com%2Fsso%2Fembed"
    "&clientId=ConnectIqSdkManager"
)
EXCHANGE_URL = "https://services.garmin.com/api/oauth/token"
SERVICE_URL = "https://sso.garmin.com/sso/embed"
TICKET_RE = re.compile(
    r"(?:ticket=|Service Ticket:?\s*)([A-Za-z0-9._-]+)"
    r"|(ST-[A-Za-z0-9._-]+)")


def find_ticket(html):
    match = TICKET_RE.search(html)
    if not match:
        return None
    return match.group(1) or match.group(2)
STATUS_RE = re.compile(r'var\s+status\s*=\s*"(.+?)"')
TITLE_RE = re.compile(r"<title>(.*?)</title>", re.IGNORECASE | re.DOTALL)


class FormParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.forms = []
        self._current = None

    def handle_starttag(self, tag, attrs):
        attr = dict(attrs)
        if tag == "form":
            self._current = {"action": attr.get("action", ""), "inputs": {}}
            self.forms.append(self._current)
        elif tag == "input" and self._current is not None:
            name = attr.get("name")
            if name:
                self._current["inputs"][name] = attr.get("value", "")

    def handle_endtag(self, tag):
        if tag == "form":
            self._current = None


def parse_forms(html):
    parser = FormParser()
    parser.feed(html)
    return parser.forms


def page_title(html):
    match = TITLE_RE.search(html)
    return match.group(1).strip() if match else ""


class Session:
    def __init__(self):
        jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(
            urllib.request.HTTPCookieProcessor(jar)
        )

    def request(self, url, data=None):
        headers = {
            "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
            "Origin": "https://sso.garmin.com",
        }
        body = None
        if data is not None:
            body = urllib.parse.urlencode(data).encode()
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        req = urllib.request.Request(url, data=body, headers=headers)
        try:
            with self.opener.open(req, timeout=30) as resp:
                return resp.status, resp.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as err:
            return err.code, err.read().decode("utf-8", "replace")


def wait_for_code():
    gist_id_file = Path(__file__).with_name("mfa_gist_id.txt")
    if not gist_id_file.exists():
        raise SystemExit("MFA code needed but tools/mfa_gist_id.txt missing")
    gist_id = gist_id_file.read_text().strip()
    url = f"https://api.github.com/gists/{gist_id}"
    print("Garmin security code sent. Waiting for code channel...",
          flush=True)
    started = datetime.now(timezone.utc)
    deadline = time.time() + 20 * 60
    while time.time() < deadline:
        req = urllib.request.Request(url, headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": "segment34mk3-ci",
        })
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                gist = json.loads(resp.read())
            files = gist.get("files", {})
            value = files.get("garmin-mfa-code.txt", {}).get(
                "content", "").strip()
            updated = datetime.strptime(
                gist.get("updated_at", ""), "%Y-%m-%dT%H:%M:%SZ"
            ).replace(tzinfo=timezone.utc)
            if re.fullmatch(r"\d{6}", value) and updated > started:
                print("Security code received, submitting.", flush=True)
                return value
        except Exception as err:  # keep polling, code window is 30 minutes
            print(f"Code channel poll failed ({err}); retrying.", flush=True)
        time.sleep(10)
    raise SystemExit("Timed out waiting for Garmin security code")


def exchange_ticket(session, ticket):
    status, body = session.request(EXCHANGE_URL, {
        "grant_type": "service_ticket",
        "client_id": "CIQ_SDK_MANAGER",
        "service_ticket": ticket,
        "service_url": SERVICE_URL,
    })
    if status != 200:
        raise SystemExit(f"Ticket exchange failed, HTTP {status}")
    return json.loads(body)


def store_token(token_resp):
    now = datetime.now(timezone.utc)
    expires = now + timedelta(seconds=int(token_resp["expires_in"]))
    refresh_expires = now + timedelta(
        seconds=int(token_resp["refresh_token_expires_in"]))
    token = {
        "accessToken": token_resp["access_token"],
        "expiresAt": expires.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "refreshToken": token_resp["refresh_token"],
        "refreshTokenExpiresIn": refresh_expires.strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    root = Path.home() / ".Garmin" / "ConnectIQ"
    root.mkdir(parents=True, exist_ok=True)
    path = root / "token.json"
    path.write_text(json.dumps(token))
    path.chmod(0o600)
    print("Garmin login complete, token stored for SDK manager CLI.")


def main():
    username = os.environ.get("GARMIN_USERNAME", "")
    password = os.environ.get("GARMIN_PASSWORD", "")
    if not username or not password:
        raise SystemExit("GARMIN_USERNAME/GARMIN_PASSWORD not set")

    session = Session()
    status, html = session.request(LOGIN_URL)
    if status != 200:
        raise SystemExit(f"Login page failed, HTTP {status}")
    forms = parse_forms(html)
    data = dict(forms[0]["inputs"]) if forms else {}
    data["username"] = username
    data["password"] = password

    status, html = session.request(LOGIN_URL, data)
    ticket = find_ticket(html)
    if ticket:
        store_token(exchange_ticket(session, ticket))
        return

    title = page_title(html)
    print(f"Login response: HTTP {status}, title: {title!r}", flush=True)
    if "mfa" not in title.lower() and "security code" not in html.lower() \
            and "verify" not in title.lower():
        status_match = STATUS_RE.search(html)
        detail = status_match.group(1) if status_match else "unknown"
        raise SystemExit(f"Login failed without MFA prompt: {detail}")

    code = wait_for_code()
    forms = parse_forms(html)
    mfa_form = next(
        (f for f in forms if any("mfa" in k.lower() or "code" in k.lower()
                                 for k in f["inputs"])),
        forms[0] if forms else {"action": "", "inputs": {}},
    )
    data = dict(mfa_form["inputs"])
    for key in list(data):
        if "mfa" in key.lower() or "code" in key.lower():
            data[key] = code
    data.setdefault("mfa-code", code)
    data.setdefault("embed", "true")
    data.setdefault("fromPage", "setupEnterMfaCode")
    action = mfa_form["action"]
    url = urllib.parse.urljoin("https://sso.garmin.com", action) if action else MFA_URL
    if "clientId=" not in url:
        sep = "&" if "?" in url else "?"
        url += (sep + "service=https%3A%2F%2Fsso.garmin.com%2Fsso%2Fembed"
                "&clientId=ConnectIqSdkManager")

    print(f"MFA form action path: "
          f"{urllib.parse.urlparse(url).path}, fields: {sorted(data)}",
          flush=True)
    status, html = session.request(url, data)
    ticket = find_ticket(html)
    if not ticket:
        status_match = STATUS_RE.search(html)
        print(f"MFA response: HTTP {status}, title: {page_title(html)!r}, "
              f"status var: {status_match.group(1) if status_match else None!r}, "
              f"has ticket text: {'ticket' in html.lower()}, "
              f"has ERROR: {'ERROR' in html}, length: {len(html)}",
              flush=True)
        # Session may now be authenticated; ask SSO for a ticket directly.
        for retry_url in (
            "https://sso.garmin.com/sso/embed?clientId=ConnectIqSdkManager"
            "&locale=en_US"
            "&service=https%3A%2F%2Fsso.garmin.com%2Fsso%2Fembed",
            LOGIN_URL,
        ):
            status, html = session.request(retry_url)
            ticket = find_ticket(html)
            print(f"Ticket retry {urllib.parse.urlparse(retry_url).path}: "
                  f"HTTP {status}, title: {page_title(html)!r}, "
                  f"ticket found: {bool(ticket)}", flush=True)
            if ticket:
                break
    if not ticket:
        raise SystemExit("MFA submit produced no service ticket")
    store_token(exchange_ticket(session, ticket))


if __name__ == "__main__":
    main()
