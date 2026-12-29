#!/usr/bin/python3
"""Unprivileged, read-only realtime dashboard server. Loopback only."""
import json
import os
import platform
import pwd
import socket
from html import escape as html_escape
import subprocess
import threading
import time
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = "127.0.0.1"
PORT = 8088
INTERVAL = 2
BASE = os.path.dirname(os.path.abspath(__file__))
SNAPSHOT = os.environ.get("VPS_DASHBOARD_SNAPSHOT", "/run/vps-dashboard/snapshot.json")
# Host allow-list starts with loopback. Tailscale MagicDNS is injected at install
# time via VPS_DASHBOARD_DNS (systemd drop-in from `tailscale status --json`).
ALLOWED_HOSTS = {
    f"127.0.0.1:{PORT}", f"localhost:{PORT}",
}
if os.environ.get("VPS_DASHBOARD_DNS"):
    dns = os.environ["VPS_DASHBOARD_DNS"].rstrip(".").lower()
    if dns:
        ALLOWED_HOSTS.update({dns, dns + ":443"})

TICKS = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
REAL_FS = {"ext2", "ext3", "ext4", "xfs", "btrfs", "zfs", "vfat", "f2fs", "ntfs", "ntfs3",
           "exfat", "fuseblk", "nfs", "nfs4", "cifs", "jfs"}


def text(path, default=""):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return default


def unescape(s):
    import re
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), s)


def pct(a, b):
    return round(100.0 * a / b, 1) if b else 0.0


class Collector:
    def __init__(self):
        self.prev_cpu = self.cpu()
        self.prev_net = self.net()
        self.prev_proc = {}
        self.prev_time = time.monotonic()
        self.history = {k: deque(maxlen=90) for k in ("cpu", "memory", "rx", "tx")}
        self.net_history = {}
        self.users = {}
        self.addresses = {}
        self.addr_time = 0
        self.snap_mtime = None
        self.snap = {}
        osrel = {}
        for line in text("/etc/os-release").splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                osrel[k] = v.strip('"')
        model = ""
        for line in text("/proc/cpuinfo").splitlines():
            if line.startswith("model name"):
                model = line.split(":", 1)[1].strip()
                break
        self.info = {
            "hostname": socket.gethostname(),
            "os": osrel.get("PRETTY_NAME", platform.system()),
            "kernel": platform.release(),
            "cpu_model": model,
            "cores": os.cpu_count() or 1,
        }
        self.processes()

    @staticmethod
    def cpu():
        out = {}
        for line in text("/proc/stat").splitlines():
            if line.startswith("cpu"):
                p = line.split()
                # guest and guest_nice are already included in user and nice.
                v = [int(x) for x in p[1:9]]
                out[p[0]] = (sum(v), v[3] + (v[4] if len(v) > 4 else 0))
        return out

    @staticmethod
    def net():
        out = {}
        for line in text("/proc/net/dev").splitlines()[2:]:
            if ":" not in line:
                continue
            name, rest = line.split(":", 1)
            v = rest.split()
            out[name.strip()] = {
                "rx": int(v[0]), "rx_packets": int(v[1]), "rx_errors": int(v[2]), "rx_drop": int(v[3]),
                "tx": int(v[8]), "tx_packets": int(v[9]), "tx_errors": int(v[10]), "tx_drop": int(v[11]),
            }
        return out

    def user(self, uid):
        if uid not in self.users:
            try:
                self.users[uid] = pwd.getpwuid(uid).pw_name
            except KeyError:
                self.users[uid] = str(uid)
        return self.users[uid]

    def processes(self, elapsed=None):
        current = {}
        rows = []
        for entry in os.scandir("/proc"):
            if not entry.name.isdigit():
                continue
            s = text(f"/proc/{entry.name}/stat")
            if not s:
                continue
            try:
                left = s.index("(")
                right = s.rindex(")")
                name = s[left + 1:right]
                f = s[right + 2:].split()
                pid = int(entry.name)
                ppid = int(f[1])
                flags = int(f[6])
                ticks = int(f[11]) + int(f[12])
                start = int(f[19])
                rss = max(0, int(f[21])) * PAGE
            except (ValueError, IndexError):
                continue
            # PF_KTHREAD
            if flags & 0x00200000:
                continue
            key = (pid, start)
            current[key] = ticks
            cpu = 0.0
            if elapsed and key in self.prev_proc:
                cpu = max(0.0, (ticks - self.prev_proc[key]) / TICKS / elapsed * 100)
            try:
                uid = os.stat(f"/proc/{pid}").st_uid
            except OSError:
                continue
            rows.append({"pid": pid, "ppid": ppid, "name": name, "user": self.user(uid),
                         "cpu": round(cpu, 1), "rss": rss, "state": f[0]})
        self.prev_proc = current
        return rows

    @staticmethod
    def disks():
        out = []
        seen = set()
        for line in text("/proc/self/mounts").splitlines():
            f = line.split()
            if len(f) < 3 or f[2] not in REAL_FS:
                continue
            device, mount, fs = unescape(f[0]), unescape(f[1]), f[2]
            try:
                st = os.stat(mount)
                v = os.statvfs(mount)
            except OSError:
                continue
            key = (st.st_dev, device)
            if key in seen:
                continue
            seen.add(key)
            total = v.f_blocks * v.f_frsize
            free = v.f_bfree * v.f_frsize
            avail = v.f_bavail * v.f_frsize
            used = total - free
            out.append({"mount": mount, "device": device, "fs": fs, "total": total,
                        "used": used, "available": avail, "percent": pct(used, used + avail),
                        "inodes": pct(v.f_files - v.f_ffree, v.f_files)})
        return sorted(out, key=lambda d: (d["mount"] != "/", d["mount"]))

    def snapshot(self):
        try:
            mt = os.stat(SNAPSHOT).st_mtime_ns
            if mt != self.snap_mtime:
                with open(SNAPSHOT, encoding="utf-8") as f:
                    raw = json.load(f)
                self.snap = {k: v for k, v in raw.items() if not k.startswith("_")}
                self.snap_mtime = mt
        except (OSError, ValueError):
            pass
        return self.snap

    def sample(self):
        now = time.monotonic()
        elapsed = max(now - self.prev_time, 0.001)
        self.prev_time = now
        cur = self.cpu()
        cpus = {}
        for k, (total, idle) in cur.items():
            pt, pi = self.prev_cpu.get(k, (total, idle))
            dt = total - pt
            cpus[k] = round(max(0, min(100, 100 * (dt - (idle - pi)) / dt)), 1) if dt > 0 else 0
        self.prev_cpu = cur

        mem = {}
        for line in text("/proc/meminfo").splitlines():
            k, _, v = line.partition(":")
            try:
                mem[k] = int(v.split()[0]) * 1024
            except (ValueError, IndexError):
                pass
        total = mem.get("MemTotal", 0)
        available = mem.get("MemAvailable", mem.get("MemFree", 0))
        swap_total = mem.get("SwapTotal", 0)
        swap_used = swap_total - mem.get("SwapFree", 0)
        memory = {
            "total": total, "used": total - available, "available": available,
            "percent": pct(total - available, total),
            "cached": mem.get("Cached", 0) + mem.get("Buffers", 0),
            "swap_total": swap_total, "swap_used": swap_used,
            "swap_percent": pct(swap_used, swap_total),
        }

        if now - self.addr_time > 30 or not self.addresses:
            try:
                p = subprocess.run(["/usr/sbin/ip", "-j", "addr"], capture_output=True, text=True, timeout=3)
                if p.returncode == 0:
                    self.addresses = {
                        i["ifname"]: [a["local"] for a in i.get("addr_info", []) if a.get("scope") != "link"]
                        for i in json.loads(p.stdout)
                    }
            except (OSError, ValueError, subprocess.SubprocessError):
                pass
            self.addr_time = now

        net = self.net()
        interfaces = []
        default_iface = self.default_interface()
        for name, n in net.items():
            prev = self.prev_net.get(name, n)
            rx = max(0, n["rx"] - prev["rx"]) / elapsed
            tx = max(0, n["tx"] - prev["tx"]) / elapsed
            h = self.net_history.setdefault(name, {"rx": deque(maxlen=90), "tx": deque(maxlen=90)})
            h["rx"].append(round(rx))
            h["tx"].append(round(tx))
            state = text(f"/sys/class/net/{name}/operstate").strip() or "unknown"
            interfaces.append({
                "name": name, "state": state, "addresses": self.addresses.get(name, []),
                "rx_rate": round(rx), "tx_rate": round(tx),
                "rx": n["rx"], "tx": n["tx"],
                "errors": n["rx_errors"] + n["tx_errors"],
                "drops": n["rx_drop"] + n["tx_drop"],
                "default": name == default_iface,
                "history": {"rx": list(h["rx"]), "tx": list(h["tx"])},
            })
        interfaces.sort(key=lambda i: (not i["default"], i["name"] != "tailscale0", i["name"] == "lo", i["name"]))
        self.prev_net = net
        primary = next((i for i in interfaces if i["default"]), None)

        procs = self.processes(elapsed)
        top_cpu = sorted(procs, key=lambda p: (-p["cpu"], -p["rss"]))[:8]
        top_mem = sorted(procs, key=lambda p: -p["rss"])[:8]
        disks = self.disks()
        snap = self.snapshot()
        load = list(os.getloadavg())
        self.history["cpu"].append(cpus.get("cpu", 0))
        self.history["memory"].append(memory["percent"])
        self.history["rx"].append(primary["rx_rate"] if primary else 0)
        self.history["tx"].append(primary["tx_rate"] if primary else 0)

        data = {
            "time": time.time(),
            "info": self.info,
            "uptime": float(text("/proc/uptime", "0").split()[0]),
            "cpu": {
                "percent": cpus.get("cpu", 0),
                "cores": [cpus[k] for k in sorted((k for k in cpus if k != "cpu"), key=lambda k: int(k[3:]))],
            },
            "load": [round(x, 2) for x in load],
            "memory": memory,
            "disks": disks,
            "network": interfaces,
            "processes": {"count": len(procs), "cpu": top_cpu, "memory": top_mem},
            "system": snap,
            "history": {k: list(v) for k, v in self.history.items()},
        }
        data["health"] = health(data)
        return data

    @staticmethod
    def default_interface():
        for line in text("/proc/net/route").splitlines()[1:]:
            f = line.split()
            if len(f) > 1 and f[1] == "00000000":
                return f[0]
        return None


def health(d):
    issues = []

    def add(level, message):
        issues.append({"level": level, "message": message})

    cpu = d["cpu"]["percent"]
    hist = d["history"]["cpu"]
    avg = sum(hist[-15:]) / len(hist[-15:]) if hist else cpu
    if avg >= 95:
        add("critical", f"CPU sustained at {avg:.0f}%")
    elif avg >= 80:
        add("warning", f"High CPU usage ({avg:.0f}%)")
    mp = d["memory"]["percent"]
    if mp >= 95:
        add("critical", f"Memory usage {mp:.0f}%")
    elif mp >= 85:
        add("warning", f"High memory usage ({mp:.0f}%)")
    if d["memory"]["swap_percent"] >= 80:
        add("warning", f"High swap usage ({d['memory']['swap_percent']:.0f}%)")
    if d["load"][1] > d["info"]["cores"] * 2:
        add("warning", "Load average is high")
    for disk in d["disks"]:
        if disk["percent"] >= 95:
            add("critical", f"Disk {disk['mount']} is {disk['percent']:.0f}% full")
        elif disk["percent"] >= 85:
            add("warning", f"Disk {disk['mount']} is {disk['percent']:.0f}% full")

    s = d["system"]
    if not s or time.time() - s.get("collected", 0) > 120:
        add("warning", "System status collector is stale or unavailable")
    for key, section in s.items():
        if isinstance(section, dict) and section.get("error"):
            add("warning", f"Could not collect {key.replace('_', ' ')}")

    def get(k):
        return (s.get(k) or {}).get("data")

    failed = get("failed_units") or []
    if failed:
        add("warning", f"{len(failed)} failed systemd unit" + ("s" if len(failed) != 1 else ""))
    up = get("updates") or {}
    if up.get("reboot_required"):
        add("warning", "Reboot required")
    if up.get("security"):
        add("warning", f"{up['security']} security update" + ("s" if up["security"] != 1 else ""))
    ts = get("tailscale")
    if ts and (ts.get("state") != "Running" or ts.get("health")):
        add("warning", "Tailscale needs attention")
    level = "critical" if any(i["level"] == "critical" for i in issues) else "warning" if issues else "healthy"
    return {"level": level, "issues": issues}


class Hub:
    def __init__(self):
        self.cond = threading.Condition()
        self.seq = 0
        self.payload = b"{}"

    def run(self):
        c = Collector()
        time.sleep(1)
        deadline = time.monotonic()
        while True:
            try:
                payload = json.dumps(c.sample(), separators=(",", ":")).encode()
                with self.cond:
                    self.payload = payload
                    self.seq += 1
                    self.cond.notify_all()
            except Exception as e:
                print(f"Sampling error: {type(e).__name__}: {e}", flush=True)
            deadline += INTERVAL
            delay = deadline - time.monotonic()
            if delay < 0:
                deadline = time.monotonic()
                delay = 0
            time.sleep(delay)


HUB = Hub()


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 32

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.connections = threading.BoundedSemaphore(40)
        self.streams = threading.BoundedSemaphore(16)

    def process_request(self, request, client_address):
        if not self.connections.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except Exception:
            self.connections.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.connections.release()

    def handle_error(self, request, client_address):
        pass


# ---------------------------------------------------------------------------
# Password login (hash and signing secret live in /etc/vps-dashboard)
# ---------------------------------------------------------------------------
import base64
import hashlib
import hmac
import secrets
from urllib.parse import parse_qs, quote

AUTH_FILE = os.environ.get("VPS_DASHBOARD_AUTH", "/etc/vps-dashboard/auth")
SECRET_FILE = os.environ.get("VPS_DASHBOARD_SECRET", "/etc/vps-dashboard/session.key")
COOKIE = "vps_session"
SESSION_LIFETIME = 7 * 86400
MAX_FAILURES = 5          # per client within the window
LOCK_SECONDS = 15 * 60
GLOBAL_FAILURES = 30      # across all clients within the window
GLOBAL_LOCK_SECONDS = 5 * 60
FAIL_WINDOW = 15 * 60


def b64u(b):
    return base64.urlsafe_b64encode(b).decode().rstrip("=")


def b64u_decode(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


class Auth:
    def __init__(self):
        self.lock = threading.Lock()
        self.auth_mtime = None
        self.record = None
        self.secret_mtime = None
        self.secret = None
        self.failures = {}
        self.global_failures = deque()
        self.global_locked_until = 0
        # Unknown-password dummy hash so a missing config costs the same time.
        self.dummy_salt = secrets.token_bytes(16)

    def _load(self):
        try:
            st = os.stat(AUTH_FILE)
            if st.st_mtime_ns != self.auth_mtime:
                with open(AUTH_FILE, encoding="utf-8") as f:
                    self.record = json.load(f)
                self.auth_mtime = st.st_mtime_ns
        except (OSError, ValueError):
            self.record = None
            self.auth_mtime = None
        try:
            st = os.stat(SECRET_FILE)
            if st.st_mtime_ns != self.secret_mtime:
                with open(SECRET_FILE, "rb") as f:
                    data = f.read().strip()
                self.secret = data if len(data) >= 32 else None
                self.secret_mtime = st.st_mtime_ns
        except OSError:
            self.secret = None
            self.secret_mtime = None

    @staticmethod
    def _derive(password, salt, n, r, p):
        return hashlib.scrypt(password.encode("utf-8"), salt=salt, n=n, r=r, p=p, dklen=32, maxmem=128 * 1024 * 1024)

    def check_password(self, password):
        with self.lock:
            self._load()
            rec = self.record
        password = password[:512]
        if not rec or rec.get("algo") != "scrypt":
            self._derive(password, self.dummy_salt, 2 ** 15, 8, 1)
            return False
        try:
            salt = base64.b64decode(rec["salt"])
            expected = base64.b64decode(rec["hash"])
            got = self._derive(password, salt, int(rec["n"]), int(rec["r"]), int(rec["p"]))
        except (KeyError, ValueError, TypeError):
            return False
        return hmac.compare_digest(got, expected)

    def generation(self):
        with self.lock:
            self._load()
            return (self.record or {}).get("generation", "")

    def sign(self, msg):
        with self.lock:
            self._load()
            secret = self.secret
        if not secret:
            return None
        return b64u(hmac.new(secret, msg.encode(), hashlib.sha256).digest())

    def issue(self):
        exp = int(time.time()) + SESSION_LIFETIME
        payload = f"v1.{exp}.{secrets.token_urlsafe(12)}.{self.generation()}"
        sig = self.sign(payload)
        return f"{payload}.{sig}" if sig else None

    def valid(self, token):
        if not token or len(token) > 300:
            return False
        parts = token.split(".")
        if len(parts) != 5 or parts[0] != "v1":
            return False
        payload = ".".join(parts[:4])
        sig = self.sign(payload)
        if not sig or not hmac.compare_digest(sig, parts[4]):
            return False
        try:
            exp = int(parts[1])
        except ValueError:
            return False
        if exp < time.time():
            return False
        gen = self.generation()
        return bool(gen) and hmac.compare_digest(parts[3], gen)

    # --- rate limiting ---
    def locked(self, client):
        now = time.time()
        with self.lock:
            if self.global_locked_until > now:
                return int(self.global_locked_until - now) + 1
            until, fails = self.failures.get(client, (0, []))
            if until > now:
                return int(until - now) + 1
        return 0

    def fail(self, client):
        now = time.time()
        with self.lock:
            until, fails = self.failures.get(client, (0, []))
            fails = [t for t in fails if t > now - FAIL_WINDOW] + [now]
            if len(fails) >= MAX_FAILURES:
                until = now + LOCK_SECONDS
                fails = []
            self.failures[client] = (until, fails)
            while self.global_failures and self.global_failures[0] < now - FAIL_WINDOW:
                self.global_failures.popleft()
            self.global_failures.append(now)
            if len(self.global_failures) >= GLOBAL_FAILURES:
                self.global_locked_until = now + GLOBAL_LOCK_SECONDS
                self.global_failures.clear()
            if len(self.failures) > 1000:
                self.failures = {k: v for k, v in self.failures.items() if v[0] > now or (v[1] and v[1][-1] > now - FAIL_WINDOW)}

    def succeed(self, client):
        with self.lock:
            self.failures.pop(client, None)


AUTH = Auth()


def safe_next(value):
    if not value or not value.startswith("/") or value.startswith("//") or "\\" in value or "\n" in value or "\r" in value:
        return "/"
    if value.startswith("/login") or value.startswith("/logout"):
        return "/"
    return value[:200]


with open(os.path.join(BASE, "index.html"), "rb") as f:
    INDEX = f.read()


def load_asset(name):
    with open(os.path.join(BASE, name), "rb") as f:
        return f.read()


DETAILS_PAGE = load_asset("details.html")
DETAILS_JS = load_asset("details.js")
COPY_JS = load_asset("copy.js")
LOGIN_PAGE = load_asset("login.html")



# ---------------------------------------------------------------------------
# Data sources page, rendered from the rulebook (single source of truth)
# ---------------------------------------------------------------------------
import re as _re
from pathlib import Path

DETAILS_SOURCES = [
    ("header", ["host"]),
    ("activity", ["sessions", "users", "history"]),
    ("cpu", ["live"]),
    ("mem", ["live"]),
    ("swap", ["storage"]),
    ("disk", ["storage"]),
    ("ssh", ["ssh"]),
    ("fw", ["firewall"]),
    ("f2b", ["firewall"]),
    ("svc", ["services"]),
    ("users", ["users", "sessions", "storage"]),
    ("upd", ["updates"]),
    ("tools", ["tooling"]),
    ("prov", ["provisioning"]),
    ("procs", ["live"]),
    ("steps", ["next-steps"]),
]


def _inline(value):
    parts = _re.split(r"(\x60[^\x60]*\x60)", value)
    out = []
    for part in parts:
        if len(part) >= 2 and part.startswith("\x60") and part.endswith("\x60"):
            out.append("<code>" + html_escape(part[1:-1]) + "</code>")
        else:
            escaped = html_escape(part)
            escaped = _re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", escaped)
            out.append(escaped)
    return "".join(out).replace("&lt;br&gt;", "<br>")


def _location(value):
    out = []
    for part in value.split("<br>"):
        part = part.strip()
        m = _re.fullmatch(r"\*\*(Root|No root):\*\* \x60(.+)\x60", part)
        if m:
            root_needed = m.group(1) == "Root"
            e = html_escape(m.group(2), quote=True)
            out.append('<div class="srccmd"><span class="priv' + (' rootneed' if root_needed else '') + '">'
                       + ("Root" if root_needed else "No root") + '</span>'
                       + '<div class="cmd"><div class="cmdrow"><code>' + e + '</code>'
                       + '<button type="button" class="copy" data-cmd="' + e + '">Copy</button></div>'
                       + '<div class="copyhint" hidden>Clipboard blocked: the command is selected, press Ctrl+C / Cmd+C.</div></div></div>')
        elif part.startswith("**Key:**"):
            out.append('<div class="srckey">' + _inline(part) + "</div>")
        elif part:
            out.append('<div class="srcpath">' + _inline(part) + "</div>")
    return "".join(out)


def parse_rulebook(md):
    sections = []
    current = None
    for raw in md.splitlines():
        line = raw.strip()
        if line.startswith("## "):
            title = line[3:]
            m = _re.search(r"\s*\{#([a-z0-9-]+)\}\s*$", title)
            sid = m.group(1) if m else _re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
            if m:
                title = title[:m.start()]
            current = {"id": sid, "title": title, "blocks": [], "rows": []}
            sections.append(current)
            continue
        if current is None or not line or line.startswith("# "):
            continue
        if line.startswith("|"):
            cells = [c.strip().replace("\\|", "|") for c in _re.split(r"(?<!\\)\|", line)][1:-1]
            if len(cells) != 4:
                raise ValueError("Invalid rulebook table row")
            if cells[0] == "Item" or all(_re.fullmatch(r":?-+:?", c) for c in cells):
                continue
            current["rows"].append(cells)
        elif line.startswith("- "):
            if not current["blocks"] or current["blocks"][-1][0] != "ul":
                current["blocks"].append(("ul", []))
            current["blocks"][-1][1].append(line[2:])
        else:
            current["blocks"].append(("p", [line]))
    return sections


HINT_FILTERS = {
    ("cpu", "live"): {"CPU and load"},
    ("mem", "live"): {"Memory"},
    ("procs", "live"): {"Processes"},
    ("disk", "storage"): {"Mounted filesystems"},
    ("swap", "storage"): {"Swap configuration"},
    ("users", "sessions"): {"Root session summary"},
    ("users", "storage"): {"Mounted filesystems"},
    ("fw", "firewall"): {"Listening ports", "UFW firewall", "Firewall logging", "Fail2ban settings", "Fail2ban bans"},
    ("f2b", "firewall"): {"Fail2ban settings", "Fail2ban bans", "Fail2ban jails and banned addresses"},
}


def _hint(panel, sections):
    selected = dict(DETAILS_SOURCES)[panel]
    body, links = [], []
    for sec in sections:
        if sec["id"] not in selected:
            continue
        links.append('<a href="/sources#' + html_escape(sec["id"], quote=True) + '">'
                     + html_escape(sec["title"]) + " →</a>")
        allowed = HINT_FILTERS.get((panel, sec["id"]))
        for row in sec["rows"]:
            if allowed and row[0] not in allowed:
                continue
            body.append('<div class="srcitem"><div class="srcname">' + html_escape(row[0]) + "</div>"
                        + _location(row[3]) + "</div>")
    return ('<details class="srchint"><summary>ⓘ Source</summary><div class="srchint-body">'
            + "".join(body) + '<div class="srclinks">' + "".join(links) + "</div></div></details>")


_RULEBOOK_CACHE = {"sig": None, "sources": b"", "details": b""}
_RULEBOOK_LOCK = threading.Lock()


def rulebook_pages():
    files = [os.path.join(BASE, n) for n in ("RULEBOOK.md", "sources.html", "details.html")]
    with _RULEBOOK_LOCK:
        sig = tuple(os.stat(f).st_mtime_ns for f in files)
        if _RULEBOOK_CACHE["sig"] == sig:
            return _RULEBOOK_CACHE
        md, template, details = [Path(f).read_text(encoding="utf-8") for f in files]
        sections = parse_rulebook(md)
        intro = md.split("\n## ", 1)[0]
        paragraphs = [x.strip() for x in intro.splitlines() if x.strip() and not x.startswith("# ")]
        toc = "".join('<a href="#' + html_escape(s["id"], quote=True) + '">' + html_escape(s["title"]) + "</a>"
                      for s in sections)
        content = ['<p class="srcintro">' + _inline(x) + "</p>" for x in paragraphs]
        content.append('<nav class="srctoc" aria-label="Rulebook sections">' + toc + "</nav>")
        for sec in sections:
            h = ['<section class="card srcsection" id="' + html_escape(sec["id"], quote=True) + '"><h2>'
                 + html_escape(sec["title"]) + "</h2>"]
            for kind, vals in sec["blocks"]:
                if kind == "ul":
                    h.append("<ul>" + "".join("<li>" + _inline(v) + "</li>" for v in vals) + "</ul>")
                else:
                    h.append("<p>" + _inline(vals[0]) + "</p>")
            if sec["rows"]:
                h.append('<div class="tablewrap"><table class="srctable"><colgroup><col class="c-item">'
                         '<col class="c-check"><col class="c-provide"><col class="c-location"></colgroup>'
                         '<thead><tr><th>Item</th><th>Check</th><th>Provide</th><th>Location</th></tr></thead><tbody>')
                for row in sec["rows"]:
                    h.append('<tr><th scope="row">' + _inline(row[0]) + '</th>'
                             '<td data-label="Check">' + _inline(row[1]) + '</td>'
                             '<td data-label="Provide">' + _inline(row[2]) + '</td>'
                             '<td data-label="Location">' + _location(row[3]) + "</td></tr>")
                h.append("</tbody></table></div>")
            h.append("</section>")
            content.append("".join(h))
        for panel, _ in DETAILS_SOURCES:
            details = details.replace("<!-- source:" + panel + " -->", _hint(panel, sections))
        _RULEBOOK_CACHE.update(
            sig=sig,
            sources=template.replace("{{CONTENT}}", "".join(content)).encode("utf-8"),
            details=details.encode("utf-8"))
        return _RULEBOOK_CACHE



class Handler(BaseHTTPRequestHandler):
    server_version = "CrushDashboard"
    sys_version = ""
    protocol_version = "HTTP/1.1"

    def setup(self):
        super().setup()
        self.connection.settimeout(15)

    def log_message(self, fmt, *args):
        pass

    def headers_common(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy",
                         "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
                         "img-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'")

    def reply(self, code, body, content_type="text/plain; charset=utf-8", extra=None):
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.headers_common()
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def allowed(self):
        if self.headers.get("Tailscale-Funnel-Request"):
            self.reply(403, b"Forbidden")
            return False
        if (self.headers.get("Host") or "").lower() not in ALLOWED_HOSTS:
            self.reply(421, b"Unrecognized host")
            return False
        return True

    def client_id(self):
        # tailscale serve proxies from loopback and sets X-Forwarded-For to the tailnet client.
        fwd = (self.headers.get("X-Forwarded-For") or "").split(",")[0].strip()
        return fwd[:64] or self.client_address[0]

    def cookies(self):
        out = {}
        for chunk in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = chunk.strip().partition("=")
            if k:
                out[k] = v
        return out

    def authenticated(self):
        return AUTH.valid(self.cookies().get(COOKIE, ""))

    def redirect(self, location, cookies=()):
        self.send_response(303)
        self.send_header("Location", location)
        self.send_header("Content-Length", "0")
        self.headers_common()
        for c in cookies:
            self.send_header("Set-Cookie", c)
        self.end_headers()

    def login_page(self, code=200, error="", nxt="/", retry_after=0):
        page = LOGIN_PAGE.decode("utf-8")
        msg = f'<p class="error" role="alert">{error}</p>' if error else ""
        page = page.replace("{{ERROR}}", msg).replace("{{NEXT}}", html_escape(safe_next(nxt), quote=True))
        extra = {"Retry-After": str(retry_after)} if retry_after else None
        self.reply(code, page.encode("utf-8"), "text/html; charset=utf-8", extra=extra)

    def unauthenticated(self, path):
        if path in ("/", "/index.html", "/details", "/details.html", "/sources", "/sources.html", "/login"):
            query = self.path.split("?", 1)[1] if "?" in self.path else ""
            nxt = path if path not in ("/login",) else (parse_qs(query).get("next") or ["/"])[0]
            self.login_page(200 if path == "/login" else 401, "", nxt)
        else:
            self.reply(401, b'{"error":"authentication required"}', "application/json; charset=utf-8")

    def do_GET(self):
        if not self.allowed():
            return
        path = self.path.split("?", 1)[0]
        if path == "/login":
            if self.authenticated():
                query = self.path.split("?", 1)[1] if "?" in self.path else ""
                self.redirect(safe_next((parse_qs(query).get("next") or ["/"])[0]))
            else:
                self.unauthenticated(path)
            return
        if path == "/logout":
            self.redirect("/login", [f"{COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Strict"])
            return
        if not self.authenticated():
            self.unauthenticated(path)
            return
        if path in ("/", "/index.html"):
            self.reply(200, INDEX, "text/html; charset=utf-8")
        elif path in ("/details", "/details.html"):
            try:
                body = rulebook_pages()["details"]
            except (OSError, ValueError):
                body = DETAILS_PAGE
            self.reply(200, body, "text/html; charset=utf-8")
        elif path in ("/sources", "/sources.html"):
            try:
                body = rulebook_pages()["sources"]
            except (OSError, ValueError):
                self.reply(503, b"Data sources are unavailable")
                return
            self.reply(200, body, "text/html; charset=utf-8")
        elif path == "/app.js":
            self.reply(200, APP, "text/javascript; charset=utf-8")
        elif path == "/details.js":
            self.reply(200, DETAILS_JS, "text/javascript; charset=utf-8")
        elif path == "/copy.js":
            self.reply(200, COPY_JS, "text/javascript; charset=utf-8")
        elif path == "/api/status":
            with HUB.cond:
                payload = HUB.payload
            self.reply(200, payload, "application/json; charset=utf-8")
        elif path == "/healthz":
            self.reply(200, b"ok\n")
        elif path == "/events":
            if self.command == "HEAD":
                self.reply(200, b"", "text/event-stream")
                return
            self.stream()
        else:
            self.reply(404, b"Not found")

    do_HEAD = do_GET

    def do_POST(self):
        self.close_connection = True
        if not self.allowed():
            return
        path = self.path.split("?", 1)[0]
        if path == "/logout":
            self.redirect("/login", [f"{COOKIE}=; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Strict"])
            return
        if path != "/login":
            self.reply(405, b"Read-only dashboard", extra={"Allow": "GET, HEAD", "Connection": "close"})
            return
        origin = self.headers.get("Origin")
        if origin and origin != "null":
            host = (self.headers.get("Host") or "").lower()
            if origin.lower() not in ("https://" + host, "http://" + host):
                self.reply(403, b"Forbidden", extra={"Connection": "close"})
                return
        try:
            length = int(self.headers.get("Content-Length") or "0")
        except ValueError:
            length = -1
        if length < 0 or length > 4096:
            self.reply(413, b"Request too large", extra={"Connection": "close"})
            return
        body = self.rfile.read(length).decode("utf-8", "replace") if length else ""
        form = parse_qs(body, keep_blank_values=True)
        password = (form.get("password") or [""])[0]
        nxt = safe_next((form.get("next") or ["/"])[0])
        client = self.client_id()
        wait = AUTH.locked(client)
        if wait:
            self.login_page(429, f"Too many failed attempts. Try again in {max(1, wait // 60)} minute" + ("s" if wait >= 120 else "") + ".", nxt, wait)
            return
        if AUTH.check_password(password):
            AUTH.succeed(client)
            token = AUTH.issue()
            if not token:
                self.login_page(503, "Login is not configured on the server.", nxt)
                return
            self.redirect(nxt, [f"{COOKIE}={token}; Path=/; Max-Age={SESSION_LIFETIME}; HttpOnly; Secure; SameSite=Strict"])
            return
        AUTH.fail(client)
        time.sleep(0.4)
        wait = AUTH.locked(client)
        if wait:
            self.login_page(429, "Too many failed attempts. Login is locked for 15 minutes.", nxt, wait)
        else:
            self.login_page(401, "Incorrect password.", nxt)

    def deny(self):
        self.close_connection = True
        self.reply(405, b"Read-only dashboard", extra={"Allow": "GET, HEAD, POST", "Connection": "close"})

    do_PUT = do_PATCH = do_DELETE = do_OPTIONS = deny

    def stream(self):
        if not self.server.streams.acquire(blocking=False):
            self.reply(503, b"Too many live viewers")
            return
        try:
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream; charset=utf-8")
            self.send_header("Connection", "close")
            self.send_header("X-Accel-Buffering", "no")
            self.headers_common()
            self.end_headers()
            self.close_connection = True
            self.wfile.write(b"retry: 2000\n\n")
            self.wfile.flush()
            seq = -1
            token = self.cookies().get(COOKIE, "")
            while True:
                if not AUTH.valid(token):
                    self.wfile.write(b"event: logout\ndata: {}\n\n")
                    self.wfile.flush()
                    return
                with HUB.cond:
                    HUB.cond.wait_for(lambda: HUB.seq != seq and HUB.seq > 0, timeout=15)
                    seq = HUB.seq
                    payload = HUB.payload
                self.wfile.write(b"event: status\ndata: " + payload + b"\n\n")
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError, TimeoutError, OSError):
            pass
        finally:
            self.server.streams.release()


APP = b""


def main():
    global APP
    with open(os.path.join(BASE, "app.js"), "rb") as f:
        APP = f.read()
    threading.Thread(target=HUB.run, daemon=True).start()
    server = Server((HOST, PORT), Handler)
    print(f"Listening on http://{HOST}:{PORT}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
