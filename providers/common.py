"""Shared transport and credential helpers for desktop provider processes."""
import fcntl
import json
import os
import tempfile
from contextlib import contextmanager
from pathlib import Path
import subprocess
from urllib.error import HTTPError
from urllib.request import HTTPRedirectHandler, Request, build_opener


class ProviderError(Exception):
    pass


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def request(url, method="GET", data=None, headers=None, *, timeout=25, limit=8_000_000):
    try:
        with build_opener(NoRedirect()).open(
            Request(url, data=data, headers=headers or {}, method=method), timeout=timeout
        ) as response:
            body = response.read(limit + 1)
            if len(body) > limit:
                raise ProviderError("Provider response exceeds the supported size")
            return body, response.headers
    except HTTPError as exc:
        errors = {
            401: "Provider authorization expired or was rejected",
            403: "Provider permission denied",
            404: "Provider record no longer exists",
            409: "Provider data changed; refresh before retrying",
            412: "Provider data changed; refresh before retrying",
            429: "Provider rate limit reached; retry later",
        }
        raise ProviderError(errors.get(exc.code, f"Provider request failed (HTTP {exc.code})")) from None


def json_request(url, method="GET", payload=None, headers=None):
    headers = {"Accept": "application/json", **(headers or {})}
    if payload is not None:
        headers["Content-Type"] = "application/json"
    body, _ = request(url, method, None if payload is None else json.dumps(payload).encode(), headers)
    return json.loads(body) if body else {}


def secret(service, action, value=None):
    command = ["secret-tool", action]
    if action == "store":
        command.append(f"--label=Nitorel Desktop · {service}")
    command.extend(["application", "com.nitorel.desktop", "service", service])
    try:
        result = subprocess.run(command, input=value, text=True, capture_output=True, timeout=45)
    except (OSError, subprocess.TimeoutExpired):
        raise ProviderError("Could not access the desktop keyring") from None
    if result.returncode == 1 and action in {"lookup", "clear"} and not result.stderr:
        return None
    if result.returncode:
        raise ProviderError("Desktop keyring is unavailable")
    return result.stdout.strip() or None


@contextmanager
def credential_lock(service):
    directory = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "nitorel-desktop"
    directory.mkdir(parents=True, mode=0o700, exist_ok=True)
    path = directory / (service + ".lock")
    descriptor = os.open(path, os.O_CREAT | os.O_NOFOLLOW | os.O_RDWR, 0o600)
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX)
        yield
    finally:
        os.close(descriptor)


def atomic_write(path, body, *, create=False):
    fd, tmp = tempfile.mkstemp(prefix=".nitorel-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(body)
            f.flush()
            os.fsync(f.fileno())
        if create:
            os.link(tmp, path)
        else:
            os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)
