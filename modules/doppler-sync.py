"""Run a tool with a Doppler-backed JSON file. Called by doppler.nix."""
import fcntl
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from datetime import datetime


@contextmanager
def file_lock(path):
    # Pi uses proper-lockfile's directory convention. Keep network I/O outside.
    lock = path.with_name(path.name + ".lock")
    deadline = time.monotonic() + 3
    while True:
        try:
            lock.mkdir(mode=0o700)
            break
        except FileExistsError:
            if time.monotonic() >= deadline:
                raise TimeoutError("file is busy")
            time.sleep(0.05)
    try:
        yield
    finally:
        lock.rmdir()


def object_value(value):
    if not isinstance(value, dict):
        raise ValueError("expected a JSON object")
    return value


def read_local(path):
    try:
        return object_value(json.loads(path.read_bytes()))
    except FileNotFoundError:
        return {}


def write_local(path, value):
    tmp = tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False)
    try:
        with tmp:
            json.dump(value, tmp)
            tmp.write("\n")
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def timestamp(entry, key):
    value = entry.get(key) if isinstance(entry, dict) else None
    if isinstance(value, (float, int)):
        return value
    if isinstance(value, str):
        try:
            return datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
        except ValueError:
            pass
    return None


class SyncedFile:
    def __init__(self, cfg):
        self.cfg = cfg
        path = Path(cfg["path"]).expanduser()
        directory = os.environ.get(cfg.get("directoryEnv", ""))
        self.path = ((Path(directory) / path.name) if directory else path).resolve()
        self.path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.base = None
        self.removed = set()

    def doppler(self, operation, *flags, payload=None):
        result = subprocess.run(
            [self.cfg["cli"], "secrets", operation, self.cfg["secret"],
             "--project", self.cfg["project"], "--config", self.cfg["config"],
             "--silent", *flags],
            input=payload or b"", stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=15, check=True,
        )
        return result.stdout

    def entries(self, data):
        if self.cfg.get("perEntry"):
            return data
        return {"": data} if data else {}

    def document(self, entries):
        return entries if self.cfg.get("perEntry") else entries.get("", {})

    def merge(self, local, remote):
        # A later refresh wins. For credentials with no timestamp use a local
        # edit made during this session, otherwise prefer the Doppler copy.
        merged = remote.copy()
        for name, entry in local.items():
            if name in remote:
                left = timestamp(entry, self.cfg.get("timeKey"))
                right = timestamp(remote[name], self.cfg.get("timeKey"))
                if left is not None and right is not None and left != right:
                    if right > left:
                        continue
                elif self.base is None or self.base.get(name) == entry:
                    continue
            merged[name] = entry
        return merged

    def sync(self, *, final=False, session=None):
        # Serialize local wrappers' read/merge/write cycles. The separate
        # shared session lock counts users even between syncs.
        with self.path.with_suffix(self.path.suffix + ".sync-lock").open("a") as mutex:
            fcntl.flock(mutex, fcntl.LOCK_EX)
            raw = self.doppler("get", "--raw", "--plain", "--no-exit-on-missing-secret")
            doc = object_value(json.loads(raw)) if raw.strip() else {}
            envelope = self.cfg.get("envelope")
            wrapped = envelope is not None and envelope in doc
            remote = self.entries(object_value(doc[envelope]) if wrapped else doc)
            with file_lock(self.path):
                local = self.entries(read_local(self.path))
                merged = self.merge(local, remote)
                if self.base is not None:
                    self.removed.update(self.base.keys() - local.keys())
                    self.removed.difference_update(local)
                visible = {k: v for k, v in merged.items() if k not in self.removed}
                if visible != local:
                    write_local(self.path, self.document(visible))
                elif self.path.exists():
                    self.path.chmod(0o600)
            # Startup only pulls. Read-only credentials must still be able
            # to launch the tool when an upload is pending.
            if self.base is not None and merged != remote:
                value = self.document(merged)
                if envelope is not None:
                    value = {**(doc if wrapped else {}), envelope: value,
                             "meta": {"lastRefreshed": int(time.time() * 1000)}}
                self.doppler("set", payload=json.dumps(value).encode())
            self.base = visible

            if final and self.cfg.get("ephemeral"):
                try:
                    fcntl.flock(session, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    return
                with file_lock(self.path):
                    if read_local(self.path) == self.document(visible):
                        self.path.unlink(missing_ok=True)


def run(cfg, command):
    sync = SyncedFile(cfg)
    with sync.path.with_suffix(sync.path.suffix + ".sessions").open("a") as session:
        fcntl.flock(session, fcntl.LOCK_SH)
        sync.sync()
        process = subprocess.Popen(command)
        for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
            signal.signal(sig, lambda number, _: process.send_signal(number))
        interval = cfg.get("syncInterval", 30)
        # A short polling interval is configurable for rapidly rotating tokens.
        while process.poll() is None:
            try:
                process.wait(timeout=interval or None)
            except subprocess.TimeoutExpired:
                try_sync(sync)
        try_sync(sync, final=True, session=session)
        return process.returncode if process.returncode >= 0 else 128 - process.returncode


def try_sync(sync, **options):
    try:
        sync.sync(**options)
    except (ValueError, OSError, subprocess.SubprocessError):
        print("Doppler file sync failed. Kept the local login file.", file=sys.stderr)


if __name__ == "__main__":
    try:
        sys.exit(run(json.loads(Path(sys.argv[1]).read_text()), sys.argv[2:]))
    except (ValueError, OSError, subprocess.SubprocessError):
        sys.exit("Cannot start with the Doppler login file. Check the file and Doppler access.")
