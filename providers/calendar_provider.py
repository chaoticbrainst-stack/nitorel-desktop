"""Google Calendar and iCloud CalDAV adapters using their existing stores."""
import base64
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET
from datetime import date, datetime, time as midnight, timedelta, timezone
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer
from typing import Protocol
from urllib.parse import parse_qs, quote, urlencode, urljoin, urlsplit
from zoneinfo import ZoneInfo

if __package__:
    from .common import ProviderError, credential_lock, json_request, request, secret
else:
    from common import ProviderError, credential_lock, json_request, request, secret

GOOGLE = "https://www.googleapis.com/calendar/v3"
TOKEN = "https://oauth2.googleapis.com/token"
DAV = "DAV:"
CAL = "urn:ietf:params:xml:ns:caldav"
APPLE = "http://apple.com/ns/ical/"


class CalendarProvider(Protocol):
    def calendars(self) -> list: ...
    def events(self, calendar, lower, upper, zone) -> list: ...
    def mutate(self, operation, payload, zone) -> dict: ...


def bounds(first, last, zone):
    start, end = date.fromisoformat(first), date.fromisoformat(last)
    if not 0 <= (end - start).days <= 62:
        raise ProviderError("Choose a Calendar range of up to 63 days")
    return (datetime.combine(start, midnight.min, zone),
            datetime.combine(end + timedelta(days=1), midnight.min, zone))


def span(payload, zone):
    if payload.get("allDay"):
        start, end = (date.fromisoformat(payload[key]) for key in ("start", "end"))
    else:
        start, end = (datetime.fromisoformat(payload[key]) for key in ("start", "end"))
        start = start.replace(tzinfo=zone) if start.tzinfo is None else start
        end = end.replace(tzinfo=zone) if end.tzinfo is None else end
    if end <= start:
        raise ProviderError("The event must end after it starts")
    return start, end


def validate_event(payload, zone):
    title = payload["title"].strip()
    if not title or len(title) > 500:
        raise ProviderError("Event title must contain 1–500 characters")
    start, end = span(payload, zone)
    recurrence = payload.get("recurrence", "").strip()
    if recurrence and (len(recurrence) > 512 or not re.fullmatch(r"FREQ=(DAILY|WEEKLY|MONTHLY|YEARLY)(;[A-Z]+=[A-Z0-9,+-]+)*", recurrence)):
        raise ProviderError("Invalid recurrence rule")
    return title, start, end, recurrence


def token_exchange(values):
    body, _ = request(TOKEN, "POST", urlencode(values).encode(),
                      {"Content-Type": "application/x-www-form-urlencoded"})
    return json.loads(body)


def google_login(configuration):
    client = configuration.get("installed", {})
    if not client.get("client_id", "").endswith(".apps.googleusercontent.com") or not client.get("client_secret"):
        raise ProviderError("Choose a Google OAuth Desktop client JSON file")
    client = {key: client[key] for key in ("client_id", "client_secret")}
    state, verifier = secrets.token_urlsafe(32), secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    result = {}

    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            url = urlsplit(self.path)
            fields = parse_qs(url.query)
            if url.path != "/callback" or not secrets.compare_digest(fields.get("state", [""])[0], state):
                self.send_error(400)
                return
            result.update({key: values[0] for key, values in fields.items()})
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(b"Return to Nitorel Desktop.")

    with HTTPServer(("127.0.0.1", 0), Callback) as listener:
        redirect = f"http://127.0.0.1:{listener.server_port}/callback"
        query = urlencode({**{key: client[key] for key in ("client_id",)}, "redirect_uri": redirect,
                           "response_type": "code", "scope": "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly",
                           "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
                           "access_type": "offline", "prompt": "consent"})
        subprocess.Popen(["xdg-open", "https://accounts.google.com/o/oauth2/v2/auth?" + query],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.monotonic() + 180
        listener.timeout = 1
        while not result and time.monotonic() < deadline:
            listener.handle_request()
    if "code" not in result or "error" in result:
        raise ProviderError("Google Calendar authorization was declined or timed out")
    data = token_exchange({**client, "code": result["code"], "code_verifier": verifier,
                           "redirect_uri": redirect, "grant_type": "authorization_code"})
    if not data.get("refresh_token"):
        raise ProviderError("Google did not grant offline access")
    with credential_lock("google-calendar"):
        secret("google-calendar", "store", json.dumps({**client, **data, "expires": time.time() + data["expires_in"]}))


class GoogleCalendar:
    def __init__(self, session):
        self.session = json.loads(session)

    def api(self, path, method="GET", payload=None, etag=None):
        if self.session["expires"] < time.time() + 60:
            with credential_lock("google-calendar"):
                current = secret("google-calendar", "lookup")
                if not current:
                    raise ProviderError("Google Calendar was disconnected")
                self.session = json.loads(current)
                if self.session["expires"] < time.time() + 60:
                    data = token_exchange({key: self.session[key] for key in ("client_id", "client_secret", "refresh_token")}
                                          | {"grant_type": "refresh_token"})
                    self.session.update(data, expires=time.time() + data["expires_in"])
                    secret("google-calendar", "store", json.dumps(self.session))
        headers = {"Authorization": "Bearer " + self.session["access_token"]}
        if etag:
            headers["If-Match"] = etag
        return json_request(GOOGLE + path, method, payload, headers)

    def pages(self, path, params):
        seen = set()
        for _ in range(75):
            response = self.api(path + "?" + urlencode(params))
            yield from response.get("items", [])
            token = response.get("nextPageToken")
            if not token:
                return
            if token in seen:
                break
            seen.add(token)
            params = {**params, "pageToken": token}
        raise ProviderError("Google Calendar pagination limit reached")

    def calendars(self):
        return [{"id": item["id"], "name": item.get("summaryOverride") or item.get("summary", ""),
                 "color": item.get("backgroundColor", ""), "writable": item.get("accessRole") in {"writer", "owner"}}
                for item in self.pages("/users/me/calendarList", {"maxResults": 250})]

    def events(self, calendar, lower, upper, zone):
        path = "/calendars/" + quote(calendar["id"], safe="") + "/events"
        for item in self.pages(path, {"singleEvents": "true", "timeMin": lower.isoformat(),
                                      "timeMax": upper.isoformat(), "maxResults": 250, "timeZone": zone.key}):
            if item.get("status") == "cancelled" or "start" not in item or "end" not in item:
                continue
            yield {
                "id": item["id"], "title": item.get("summary", "Busy"),
                "start": item["start"].get("dateTime") or item["start"].get("date"),
                "end": item["end"].get("dateTime") or item["end"].get("date"),
                "allDay": "date" in item["start"], "etag": item.get("etag", ""),
                "recurring": bool(item.get("recurringEventId")), "description": item.get("description", ""),
            }

    def mutate(self, operation, payload, zone):
        path = "/calendars/" + quote(payload["calendar"], safe="") + "/events"
        if operation != "create":
            path += "/" + quote(payload["id"], safe="")
            if not payload.get("etag"):
                raise ProviderError("Refresh this event before editing")
        if operation == "delete":
            self.api(path + "?sendUpdates=none", "DELETE", etag=payload["etag"])
            return {}
        title, start, end, recurrence = validate_event(payload, zone)
        def moment(value):
            return ({"dateTime": value.isoformat(), "timeZone": zone.key}
                    if isinstance(value, datetime) else {"date": value.isoformat()})
        event = {"summary": title, "start": moment(start), "end": moment(end),
                 "description": payload.get("description", "")}
        if recurrence:
            event["recurrence"] = ["RRULE:" + recurrence]
        if operation == "create":
            event["id"] = str(uuid.UUID(payload["requestId"])).replace("-", "")
        result = self.api(path + "?sendUpdates=none", "POST" if operation == "create" else "PATCH",
                          event, payload.get("etag"))
        return {"id": result["id"]}


def apple_url(base, href):
    url = urljoin(base, href)
    parsed = urlsplit(url)
    if (parsed.scheme != "https" or not re.fullmatch(r"(?:p[0-9]+-)?caldav\.icloud\.com", parsed.hostname or "")
            or parsed.port not in {None, 443} or parsed.username or parsed.password or parsed.query or parsed.fragment):
        raise ProviderError("Unexpected iCloud CalDAV endpoint")
    return url


class AppleCalendar:
    origin = "https://caldav.icloud.com/"

    def __init__(self, session):
        data = json.loads(session)
        credentials = f"{data['username']}:{data['password']}".encode()
        self.authorization = "Basic " + base64.b64encode(credentials).decode()

    def send(self, url, method, body=None, **headers):
        return request(apple_url(self.origin, url), method, body,
                       {"Authorization": self.authorization, **headers})

    def properties(self, url, depth, *properties):
        query = ET.Element(f"{{{DAV}}}propfind")
        prop = ET.SubElement(query, f"{{{DAV}}}prop")
        for name in properties:
            ET.SubElement(prop, name)
        response, _ = self.send(url, "PROPFIND", ET.tostring(query), Depth=str(depth),
                                **{"Content-Type": "application/xml"})
        return ET.fromstring(response).findall(f"{{{DAV}}}response")

    def calendars(self):
        root = self.properties(self.origin, 0, f"{{{DAV}}}current-user-principal")
        principal = root[0].findtext(f".//{{{DAV}}}current-user-principal/{{{DAV}}}href")
        principal = apple_url(self.origin, principal)
        props = self.properties(principal, 0, f"{{{CAL}}}calendar-home-set")
        home = apple_url(principal, props[0].findtext(f".//{{{CAL}}}calendar-home-set/{{{DAV}}}href"))
        items = self.properties(home, 1, f"{{{DAV}}}displayname", f"{{{DAV}}}resourcetype",
                                f"{{{APPLE}}}calendar-color", f"{{{DAV}}}current-user-privilege-set")
        return [{"id": apple_url(home, item.findtext(f"{{{DAV}}}href")),
                 "name": item.findtext(f".//{{{DAV}}}displayname", "iCloud Calendar"),
                 "color": item.findtext(f".//{{{APPLE}}}calendar-color", "")[:7],
                 "writable": any(item.find(f".//{{{DAV}}}privilege/{{{DAV}}}{key}") is not None
                                 for key in ("write", "write-content", "all"))}
                for item in items if item.find(f".//{{{DAV}}}resourcetype/{{{CAL}}}calendar") is not None]

    def events(self, calendar, lower, upper, zone):
        from icalendar import Calendar
        frame = {"start": lower.astimezone(timezone.utc).strftime("%Y%m%dT%H%M%SZ"),
                 "end": upper.astimezone(timezone.utc).strftime("%Y%m%dT%H%M%SZ")}
        query = ET.Element(f"{{{CAL}}}calendar-query")
        prop = ET.SubElement(query, f"{{{DAV}}}prop")
        ET.SubElement(prop, f"{{{DAV}}}getetag")
        data = ET.SubElement(prop, f"{{{CAL}}}calendar-data")
        ET.SubElement(data, f"{{{CAL}}}expand", frame)
        top = ET.SubElement(ET.SubElement(query, f"{{{CAL}}}filter"), f"{{{CAL}}}comp-filter", name="VCALENDAR")
        ET.SubElement(ET.SubElement(top, f"{{{CAL}}}comp-filter", name="VEVENT"), f"{{{CAL}}}time-range", frame)
        result, _ = self.send(calendar["id"], "REPORT", ET.tostring(query), Depth="1",
                              **{"Content-Type": "application/xml"})
        for resource in ET.fromstring(result).findall(f"{{{DAV}}}response"):
            raw = resource.findtext(f".//{{{CAL}}}calendar-data")
            if not raw:
                continue
            for event in Calendar.from_ical(raw).walk("VEVENT"):
                if event.get("STATUS") == "CANCELLED":
                    continue
                start = event.decoded("DTSTART")
                all_day = not isinstance(start, datetime)
                end = event.decoded("DTEND") if event.get("DTEND") else start + (
                    event.decoded("DURATION") if event.get("DURATION") else timedelta(days=int(all_day)))
                def stamp(value):
                    if isinstance(value, datetime) and value.tzinfo is None:
                        value = value.replace(tzinfo=zone)
                    return value.isoformat()
                yield {"id": apple_url(calendar["id"], resource.findtext(f"{{{DAV}}}href")),
                       "title": str(event.get("SUMMARY", "Busy")), "start": stamp(start), "end": stamp(end),
                       "allDay": all_day, "recurring": bool(event.get("RECURRENCE-ID") or event.get("RRULE")),
                       "description": str(event.get("DESCRIPTION", "")),
                       "etag": resource.findtext(f".//{{{DAV}}}getetag", "")}

    def mutate(self, operation, payload, zone):
        from icalendar import Calendar, Event, Timezone, vRecur
        creating = operation == "create"
        if creating:
            identifier = str(uuid.UUID(payload["requestId"]))
            url = urljoin(payload["calendar"].rstrip("/") + "/", identifier + ".ics")
            headers = {"If-None-Match": "*"}
            calendar = Calendar()
            calendar.add("prodid", "-//Nitorel Desktop//Calendar//EN")
            calendar.add("version", "2.0")
            event = Event()
            event.add("uid", identifier)
            calendar.add_component(event)
        else:
            url = payload["id"]
            if not payload.get("etag"):
                raise ProviderError("Refresh this event before editing")
            headers = {"If-Match": payload["etag"]}
            body, _ = self.send(url, "GET", None, **headers)
            calendar = Calendar.from_ical(body)
            events = calendar.walk("VEVENT")
            if (len(events) != 1 or any(events[0].get(key) for key in
                                       ("RRULE", "RDATE", "RECURRENCE-ID", "ATTENDEE", "ORGANIZER"))):
                raise ProviderError("Edit recurring or shared events in iCloud Calendar")
            event = events[0]
            if operation == "delete":
                self.send(url, "DELETE", None, **headers)
                return {}
        title, start, end, recurrence = validate_event(payload, zone)
        for name, value in (("summary", title), ("dtstart", start), ("dtend", end),
                            ("description", payload.get("description", "")), ("dtstamp", datetime.now(timezone.utc))):
            event.pop(name.upper(), None)
            event.add(name, value)
        event.pop("DURATION", None)
        if recurrence:
            event.add("rrule", vRecur.from_ical(recurrence))
        if isinstance(start, datetime) and start.tzinfo is zone and not calendar.walk("VTIMEZONE"):
            calendar.add_component(Timezone.from_tzinfo(zone))
        self.send(url, "PUT", calendar.to_ical(), **{"Content-Type": "text/calendar; charset=utf-8", **headers})
        return {"id": url}


PROVIDERS = {"google": GoogleCalendar, "icloud": AppleCalendar}


def execute(op, payload):
    if op == "connect":
        provider = payload["provider"]
        if provider == "google":
            google_login(payload["configuration"])
        elif provider == "icloud":
            session = json.dumps({"username": payload["username"].strip(), "password": payload["password"].strip()})
            AppleCalendar(session).calendars()
            secret("icloud-calendar", "store", session)
        else:
            raise ProviderError("Unknown Calendar provider")
        return {}
    if op == "disconnect":
        provider = payload["provider"]
        if provider not in PROVIDERS:
            raise ProviderError("Unknown Calendar provider")
        with credential_lock(provider + "-calendar"):
            secret(provider + "-calendar", "clear")
        return {}
    zone_name = payload.get("zone") or os.environ.get("TZ")
    if not zone_name:
        local = str(Path("/etc/localtime").resolve())
        zone_name = local.split("/zoneinfo/", 1)[-1] if "/zoneinfo/" in local else "UTC"
    zone = ZoneInfo(zone_name)
    if op == "list":
        lower, upper = bounds(payload["from"], payload["to"], zone)
        calendars, events, errors, connected = [], [], {}, []
        hidden = {tuple(value) for value in payload.get("hidden", [])}
        for name, adapter in PROVIDERS.items():
            try:
                session = secret(name + "-calendar", "lookup")
                if not session:
                    continue
                connected.append(name)
                client = adapter(session)
                for info in client.calendars():
                    calendars.append({**info, "provider": name})
                    if (name, info["id"]) not in hidden:
                        events.extend({**event, "provider": name, "calendar": info["id"],
                                       "calendarName": info["name"], "color": info["color"],
                                       "writable": info["writable"] and not event["recurring"]}
                                      for event in client.events(info, lower, upper, zone))
            except (ProviderError, OSError, ValueError, KeyError, IndexError, ImportError) as exc:
                errors[name] = str(exc) if isinstance(exc, ProviderError) else "Calendar could not be loaded"
        return {"calendars": calendars, "events": events, "errors": errors, "connected": connected}
    if op in {"create", "update", "delete"}:
        name = payload["provider"]
        session = secret(name + "-calendar", "lookup")
        if not session:
            raise ProviderError("Connect this Calendar provider")
        return PROVIDERS[name](session).mutate(op, payload, zone)
    raise ProviderError("Unsupported Calendar operation")


if __name__ == "__main__":
    try:
        data = json.loads(sys.stdin.buffer.read(1_100_000) or "{}")
        print(json.dumps({"ok": True, **execute(sys.argv[1], data)}, ensure_ascii=False))
    except ProviderError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        sys.exit(1)
    except (OSError, ValueError, KeyError, TypeError, IndexError, ImportError, ET.ParseError):
        print(json.dumps({"ok": False, "error": "Calendar configuration or provider response could not be read"}))
        sys.exit(1)
