#!/usr/bin/python3
"""Read-only privileged snapshot collector for the VPS status dashboard."""
import collections
import datetime
import json
import os
import re
import subprocess
import tempfile
import time

OUT_DIR = "/run/vps-dashboard"
OUT = os.path.join(OUT_DIR, "snapshot.json")
ENV = {"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "LC_ALL": "C", "HOME": "/tmp", "DOCKER_CONFIG": "/tmp/docker"}


def run(args, timeout=8):
    p = subprocess.run(args, capture_output=True, text=True, errors="replace", timeout=timeout, env=ENV)
    if p.returncode:
        raise RuntimeError(f"{os.path.basename(args[0])} exited with status {p.returncode}")
    return p.stdout


def iso(value):
    if not value or value.startswith("0001-"):
        return None
    try:
        return datetime.datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def ports():
    import ipaddress
    out = []
    for line in run(["ss", "-H", "-tulnpe"]).splitlines():
        f = line.split(None, 6)
        if len(f) < 6:
            continue
        local = f[4]
        host, _, port = local.rpartition(":")
        host = host.replace("[", "").replace("]", "")
        bare = host.split("%")[0]
        scope = "public"
        try:
            ip = ipaddress.ip_address(bare)
            if ip.is_loopback:
                scope = "local"
            elif ip in ipaddress.ip_network("100.64.0.0/10") or ip in ipaddress.ip_network("fd7a:115c:a1e0::/48"):
                scope = "tailscale"
        except ValueError:
            pass
        if "%tailscale0" in host:
            scope = "tailscale"
        names = []
        if len(f) > 6:
            names = sorted(set(re.findall(r'\("([^"]+)"', f[6])))
        process = ", ".join(names)
        if not process and len(f) > 6:
            cg = re.search(r"(?:^|\s)cgroup:(\S+)", f[6])
            if cg:
                group = cg.group(1).rstrip("/").split("/")[-1]
                process = group[:-8] if group.endswith(".service") else group
                if group.startswith("init.scope"):
                    process = "systemd"
        out.append({
            "proto": f[0].upper(),
            "address": host,
            "port": int(port) if port.isdigit() else port,
             "process": process or "—",
            "scope": scope,
        })
    return sorted(out, key=lambda x: (x["port"] if isinstance(x["port"], int) else 0, x["proto"], x["address"]))


def failed_units():
    data = json.loads(run(["systemctl", "list-units", "--failed", "--output=json", "--no-pager", "--plain"]) or "[]")
    return [{"unit": d.get("unit"), "sub": d.get("sub"), "description": d.get("description")} for d in data]


def docker():
    out = []
    for line in run(["docker", "ps", "-a", "--no-trunc", "--format", "{{json .}}"]).splitlines():
        d = json.loads(line)
        out.append({
            "name": d.get("Names"),
            "image": d.get("Image"),
            "state": d.get("State"),
            "status": d.get("Status"),
            "ports": d.get("Ports"),
        })
    return out


def fail2ban():
    status = run(["fail2ban-client", "status"])
    m = re.search(r"Jail list:\s*(.*)", status)
    jails = [j.strip() for j in m.group(1).split(",") if j.strip()] if m else []
    out = []
    for j in jails:
        s = run(["fail2ban-client", "status", j])

        def num(label):
            mm = re.search(re.escape(label) + r":\s*(\d+)", s)
            return int(mm.group(1)) if mm else 0

        mm = re.search(r"Banned IP list:\s*(.*)", s)
        out.append({
            "jail": j,
            "current_failed": num("Currently failed"),
            "total_failed": num("Total failed"),
            "current_banned": num("Currently banned"),
            "total_banned": num("Total banned"),
            "ips": mm.group(1).split() if mm else [],
        })
    return out


def f2b_get(jail, key):
    """Read one jail setting. Returns stripped text, or None when unsupported."""
    out, rc = run_out(["fail2ban-client", "get", jail, key], timeout=5)
    if rc:
        return None
    return out.strip()


def f2b_int(jail, key):
    v = f2b_get(jail, key)
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return None


def f2b_epoch(text):
    # fail2ban prints ban times in the server's local time (UTC on these hosts).
    try:
        dt = datetime.datetime.strptime(text.strip(), "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None
    return dt.astimezone().timestamp()


def f2b_banned(jail, fallback_ips):
    """Banned IPs with ban start, duration, and end where fail2ban reports them.

    'fail2ban-client get <jail> banip --with-time' works on fail2ban 1.0.2 and
    1.1.0. If it is unavailable, fall back to the plain IP list from status.
    """
    out, rc = run_out(["fail2ban-client", "get", jail, "banip", "--with-time"], timeout=5)
    rows = []
    if rc == 0:
        for line in out.splitlines():
            m = re.match(r"\s*(\S+)\s+(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s*\+\s*(-?\d+)\s*=\s*(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)", line)
            if m:
                seconds = int(m.group(3))
                rows.append({
                    "ip": m.group(1),
                    "banned_at": f2b_epoch(m.group(2)),
                    "bantime": seconds if 0 <= seconds < 10 ** 9 else None,
                    "until": f2b_epoch(m.group(4)) if seconds >= 0 else None,
                })
            elif line.strip() and re.fullmatch(r"[0-9A-Fa-f:.]+(/\d+)?", line.strip()):
                rows.append({"ip": line.strip(), "banned_at": None, "bantime": None, "until": None})
        if rows or not fallback_ips:
            return rows, True
    return [{"ip": ip, "banned_at": None, "bantime": None, "until": None} for ip in fallback_ips], False


def fail2ban_jails(live):
    """Per-jail settings, allow-list, and banned IPs for the Fail2ban panel."""
    version = None
    out, rc = run_out(["fail2ban-client", "version"], timeout=5)
    m = re.search(r"(\d+\.\d+\.\d+)", out or "")
    if rc == 0 and m:
        version = m.group(1)
    if not isinstance(live, list):
        return {"active": False, "version": version, "jails": []}
    jails = []
    for entry in live:
        j = entry.get("jail")
        if not j or not re.fullmatch(r"[A-Za-z0-9_.-]+", j):
            continue
        inc = f2b_get(j, "bantime.increment")
        banned, with_time = f2b_banned(j, entry.get("ips") or [])
        for b in banned:
            b["unban_command"] = "sudo fail2ban-client set " + j + " unbanip " + b["ip"]
        ignore = f2b_get(j, "ignoreip") or ""
        ignore_list = [x.strip() for x in re.findall(r"^[|\x60]- (.+)$", ignore, re.M)]
        jm = f2b_get(j, "journalmatch")
        if jm:
            lines = [l.strip() for l in jm.splitlines() if l.strip() and not l.lower().startswith("current match")]
            jm = " ".join(lines)
            if not jm or jm.lower().startswith("no journal"):
                jm = None
        actions = f2b_get(j, "actions") or ""
        am = re.search(r"following actions:\s*(.*)", actions)
        jails.append({
            "jail": j,
            "current_banned": entry.get("current_banned"),
            "total_banned": entry.get("total_banned"),
            "current_failed": entry.get("current_failed"),
            "total_failed": entry.get("total_failed"),
            "findtime": f2b_int(j, "findtime"),
            "maxretry": f2b_int(j, "maxretry"),
            "bantime": f2b_int(j, "bantime"),
            "increment": None if inc is None else inc.strip().lower() in ("true", "1", "yes", "on"),
            "increment_factor": f2b_get(j, "bantime.factor"),
            "increment_maxtime": f2b_int(j, "bantime.maxtime"),
            "journalmatch": jm,
            "actions": am.group(1).strip() if am else None,
            "ignoreip": ignore_list,
            "banned": banned,
            "ban_times": with_time,
        })
    return {"active": True, "version": version, "checked": time.time(), "jails": jails}


def parse_ssh(msg):
    m = re.match(r"Failed (\S+) for (invalid user )?(.*?) from (\S+) port (\d+)", msg)
    if m:
        return {"kind": "failure", "user": m.group(3)[:80], "ip": m.group(4), "reason": "Failed " + m.group(1)}
    m = re.match(r"Invalid user (.*?) from (\S+)(?: port \d+)?", msg)
    if m:
        return {"kind": "rejected", "user": m.group(1)[:80], "ip": m.group(2), "reason": "Invalid user"}
    m = re.match(r"User (.*?) from (\S+)(?: port \d+)? not allowed because (.*)", msg)
    if m:
        return {"kind": "rejected", "user": m.group(1)[:80], "ip": m.group(2), "reason": "User not allowed"}
    m = re.match(r"maximum authentication attempts exceeded for (?:invalid user )?(.*?) from (\S+) port (\d+)", msg, re.I)
    if m:
        return {"kind": "rejected", "user": m.group(1)[:80], "ip": m.group(2), "reason": "Too many attempts"}
    m = re.match(r"Connection closed by authenticating user (.*?) (\S+) port (\d+) \[preauth\]", msg)
    if m:
        return {"kind": "rejected", "user": m.group(1)[:80], "ip": m.group(2), "reason": "Closed during authentication"}
    return None


def ssh_failures(prev):
    now = time.time()
    state = prev.get("_ssh", {})
    cursor = state.get("cursor")
    events = [e for e in state.get("events", []) if e["time"] >= now - 7 * 86400]
    args = ["journalctl", "--no-pager", "-o", "json", "--output-fields=MESSAGE,_PID,_BOOT_ID",
            "SYSLOG_IDENTIFIER=sshd", "SYSLOG_IDENTIFIER=sshd-session", "SYSLOG_IDENTIFIER=sshd-auth"]
    if cursor:
        args += ["--after-cursor=" + cursor]
    else:
        args += ["--since", "-7 days"]

    def consume(command):
        nonlocal cursor
        p = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                             errors="replace", env=ENV)
        import threading
        timer = threading.Timer(20, p.kill)
        timer.start()
        try:
            assert p.stdout is not None
            for line in p.stdout:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                cursor = d.get("__CURSOR", cursor)
                msg = d.get("MESSAGE", "")
                if not isinstance(msg, str):
                    continue
                parsed = parse_ssh(msg)
                if not parsed:
                    continue
                parsed.update({
                    "time": int(d.get("__REALTIME_TIMESTAMP", "0")) / 1e6,
                    "conn": str(d.get("_BOOT_ID", ""))[:8] + ":" + str(d.get("_PID", "")),
                })
                events.append(parsed)
            rc = p.wait()
        finally:
            timer.cancel()
            if p.poll() is None:
                p.kill()
        if rc:
            raise RuntimeError("journalctl could not read SSH logs")

    try:
        consume(args)
    except RuntimeError:
        if not cursor:
            raise
        cursor = None
        events.clear()
        consume(args[:-1] + ["--since", "-7 days"])

    # A rejected connection can also log one or more Failed authentication lines.
    failed_conns = {e["conn"] + "|" + e["ip"] for e in events if e["kind"] == "failure"}
    seen = set()
    effective = []
    for e in events:
        key = e["conn"] + "|" + e["ip"]
        if e["kind"] == "rejected":
            if key in failed_conns or key in seen:
                continue
            seen.add(key)
        effective.append(e)
    effective.sort(key=lambda e: e["time"], reverse=True)

    day = [e for e in effective if e["time"] >= now - 86400]
    top = collections.Counter(e["ip"] for e in day)
    buckets = [0] * 24
    for e in day:
        idx = int((now - e["time"]) // 3600)
        if 0 <= idx < 24:
            buckets[23 - idx] += 1
    result = {
        "last_hour": sum(1 for e in effective if e["time"] >= now - 3600),
        "last_24h": len(day),
        "last_7d": len(effective),
        "unique_24h": len(top),
        "top_ips": [{"ip": ip, "count": n} for ip, n in top.most_common(5)],
        "hourly": buckets,
        "recent": [{k: e[k] for k in ("time", "ip", "user", "reason")} for e in effective[:12]],
    }
    # Bound retained state on heavily attacked hosts.
    events.sort(key=lambda e: e["time"])
    return result, {"cursor": cursor, "events": events[-20000:]}


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def updates(prev):
    now = time.time()
    sig = []
    for path in ("/var/lib/dpkg/status", "/var/lib/apt/lists", "/var/cache/apt/pkgcache.bin"):
        try:
            st = os.stat(path)
            sig.append(st.st_mtime_ns)
        except OSError:
            sig.append(0)
    old = prev.get("updates")
    if old and not old.get("error"):
        data = old["data"]
        if data.get("signature") == sig and now - data.get("checked", 0) < 600:
            cached = dict(data)
            cached["reboot_required"] = os.path.exists("/run/reboot-required")
            cached["reboot_packages"] = sorted(set(read_text("/run/reboot-required.pkgs").split()))
            return cached
    text = run(["apt", "list", "--upgradable"], timeout=30)
    packages = []
    for line in text.splitlines():
        m = re.match(r"([^/\s]+)/(\S+)\s+(\S+)\s+(\S+)(?:\s+\[upgradable from: (.*)\])?", line)
        if m:
            packages.append({
                "name": m.group(1),
                "new": m.group(3),
                "old": m.group(5) or "",
                "security": "-security" in m.group(2),
            })
    held = [l.strip() for l in run(["apt-mark", "showhold"]).splitlines() if l.strip()]
    return {
        "count": len(packages),
        "security": sum(1 for p in packages if p["security"]),
        "packages": packages[:100],
        "held": held,
        "reboot_required": os.path.exists("/run/reboot-required"),
        "reboot_packages": sorted(set(read_text("/run/reboot-required.pkgs").split())),
        "checked": now,
        "signature": sig,
    }


def tailscale():
    d = json.loads(run(["tailscale", "status", "--json", "--peers=true"]))

    def node(n, own=False):
        return {
            "name": (n.get("DNSName") or "").split(".")[0] or n.get("HostName") or "unknown",
            "dns": (n.get("DNSName") or "").rstrip("."),
            "os": n.get("OS") or "",
            "ip": (n.get("TailscaleIPs") or [""])[0],
            "online": bool(n.get("Online")),
            "active": bool(n.get("Active")),
            "last_seen": iso(n.get("LastSeen")),
            "self": own,
        }

    peers = [node(n) for n in (d.get("Peer") or {}).values()]
    peers.sort(key=lambda p: (not p["online"], p["name"].lower()))
    return {
        "state": d.get("BackendState"),
        "self": node(d.get("Self") or {}, True),
        "peers": peers,
        "online": sum(1 for p in peers if p["online"]),
        "total": len(peers),
        "health": d.get("Health") or [],
    }



# ---------------------------------------------------------------------------
# Details report (slow-changing data, cached)
# ---------------------------------------------------------------------------

DETAILS_INTERVAL = 300
TOOL_PATH = "/home/linuxbrew/.linuxbrew/bin:/usr/local/bin:/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin"
KEY_TYPES = ("ssh-", "ecdsa-", "sk-ssh-", "sk-ecdsa-")


def run_out(args, timeout=10, env=None):
    """Return stdout even on non-zero exit (some tools report on failure)."""
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace", timeout=timeout,
                           env=env or ENV, cwd="/tmp")
        return (p.stdout or "") + (p.stderr or ""), p.returncode
    except (OSError, subprocess.SubprocessError) as e:
        return f"{type(e).__name__}: {e}", -1


def boot_time():
    for line in read_text("/proc/stat").splitlines():
        if line.startswith("btime "):
            return float(line.split()[1])
    return time.time() - float(read_text("/proc/uptime").split()[0])


def parse_iso_utc(s):
    try:
        return datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def platform_details():
    virt, _ = run_out(["systemd-detect-virt"], timeout=5)
    virt = virt.strip() or "unknown"
    sys_vendor = read_text("/sys/class/dmi/id/sys_vendor").strip()
    product = read_text("/sys/class/dmi/id/product_name").strip()
    label = {"kvm": "KVM", "qemu": "QEMU"}.get(virt, virt)
    if "qemu" in sys_vendor.lower() and virt == "kvm":
        label = "KVM / QEMU"
    # Provider hints: cloud-init data and the original hostname (never user secrets).
    hints = " ".join([
        read_text("/var/lib/cloud/instance/datasource"),
        read_text("/var/lib/cloud/instance/cloud-config.txt")[:20000],
        read_text("/etc/hostname"),
    ]).lower()
    provider = "Cloudzy" if "cloudzy" in hints or "panelzy" in hints or os.path.exists("/etc/ssh/sshd_config.d/99-panelzy.conf") else ""
    location = ""
    m = re.search(r"hostname:\s*\S*?(utah|florida|dallas|frankfurt|london|amsterdam|new-?york|los-?angeles|chicago|singapore|tokyo|miami|ashburn|seattle|atlanta|paris|toronto)\S*", hints)
    if m:
        location = {"utah": "Utah", "ogden": "Ogden, Utah"}.get(m.group(1), m.group(1).replace("-", " ").title())
        if location == "Utah":
            location = "Ogden, Utah" if provider == "Cloudzy" else "Utah"
    td, _ = run_out(["timedatectl", "show"], timeout=5)
    tinfo = dict(l.split("=", 1) for l in td.splitlines() if "=" in l)
    model = ""
    for line in read_text("/proc/cpuinfo").splitlines():
        if line.startswith("model name"):
            model = line.split(":", 1)[1].strip()
            break
    swaps = []
    for line in read_text("/proc/swaps").splitlines()[1:]:
        f = line.split()
        if len(f) >= 4:
            swaps.append({"name": f[0], "type": f[1], "size_kb": int(f[2]), "used_kb": int(f[3])})
    try:
        swappiness = int(read_text("/proc/sys/vm/swappiness").strip())
    except ValueError:
        swappiness = None
    return {
        "virt": virt,
        "virt_label": label,
        "sys_vendor": sys_vendor,
        "product": product,
        "provider": provider,
        "location": location,
        "ntp_enabled": tinfo.get("NTP") == "yes",
        "ntp_synchronized": tinfo.get("NTPSynchronized") == "yes",
        "timezone": tinfo.get("Timezone", ""),
        "boot_time": boot_time(),
        "cpu_model": model,
        "swaps": swaps,
        "swappiness": swappiness,
    }


def sshd_effective(extra=None):
    args = ["sshd", "-T"] + (extra or [])
    out, rc = run_out(args, timeout=8)
    if rc:
        return {}
    d = {}
    for line in out.splitlines():
        k, _, v = line.partition(" ")
        k = k.lower()
        d[k] = (d[k] + " " + v.strip()) if k in d and k in ("allowusers", "allowgroups", "denyusers") else v.strip()
    return d


def ssh_config_files():
    files = ["/etc/ssh/sshd_config"]
    try:
        files += sorted(os.path.join("/etc/ssh/sshd_config.d", f) for f in os.listdir("/etc/ssh/sshd_config.d") if f.endswith(".conf"))
    except OSError:
        pass
    return files


def ssh_details():
    g = sshd_effective()
    ports = []
    out, rc = run_out(["sshd", "-T"], timeout=8)
    for line in out.splitlines():
        if line.startswith("port "):
            ports.append(line.split()[1])
    users = sorted(set((g.get("allowusers") or "").split()))
    candidates = set(users)
    for pw in pwd_users():
        candidates.add(pw)
    matches = []
    overrides = []
    for path in ssh_config_files():
        current = None
        for raw in read_text(path).splitlines():
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split(None, 1)
            key = parts[0].lower()
            val = parts[1].strip() if len(parts) > 1 else ""
            if key == "match":
                current = {"file": path, "criteria": val, "settings": {}}
                matches.append(current)
                toks = val.split()
                for i, t in enumerate(toks):
                    if t.lower() == "user" and i + 1 < len(toks):
                        candidates.update(u.lstrip("!") for u in toks[i + 1].split(",") if "*" not in u and "?" not in u)
                continue
            if key == "include":
                current = None
                continue
            if current is not None:
                current["settings"][key] = val
            elif os.path.basename(path) != "01-vps-hardening.conf" and path != "/etc/ssh/sshd_config":
                if key in ("passwordauthentication", "permitrootlogin", "kbdinteractiveauthentication", "permitemptypasswords"):
                    overrides.append({"file": os.path.basename(path), "key": key, "value": val})
    exceptions = []
    for m in matches:
        crit = m["criteria"]
        toks = crit.split()
        musers, addrs, negate = [], [], False
        for i, t in enumerate(toks):
            if t.lower() == "user" and i + 1 < len(toks):
                musers += toks[i + 1].split(",")
            if t.lower() == "address" and i + 1 < len(toks):
                for a in toks[i + 1].split(","):
                    if a.startswith("!"):
                        negate = True
                        a = a[1:]
                    addrs.append(a)
        test_addr = "100.64.0.1" if any(a.startswith("100.64.") for a in addrs) and not negate else "203.0.113.10"
        if addrs and not negate and not any(a.startswith("100.64.") for a in addrs):
            test_addr = addrs[0].split("/")[0]
        for u in musers or [""]:
            if not u or u.startswith("!"):
                continue
            eff = sshd_effective(["-C", f"user={u},addr={test_addr},host=localhost"])
            exceptions.append({
                "user": u,
                "criteria": crit,
                "file": m["file"],
                "settings": m["settings"],
                "test_address": test_addr,
                "effective_password": eff.get("passwordauthentication"),
                "effective_denyusers": eff.get("denyusers", ""),
                "effective_allowusers": eff.get("allowusers", ""),
            })
    # Accepted logins since boot, grouped by method/user/source class.
    logins = collections.Counter()
    out, _ = run_out(["journalctl", "-b", "--no-pager", "-o", "cat", "SYSLOG_IDENTIFIER=sshd",
                      "SYSLOG_IDENTIFIER=sshd-session"], timeout=15)
    import ipaddress
    public_key_users = collections.Counter()
    for line in out.splitlines():
        mm = re.match(r"Accepted (\S+) for (\S+) from (\S+) port", line)
        if not mm:
            continue
        method, user, ip = mm.groups()
        try:
            a = ipaddress.ip_address(ip)
            ts = a in ipaddress.ip_network("100.64.0.0/10") or a in ipaddress.ip_network("fd7a:115c:a1e0::/48")
        except ValueError:
            ts = False
        logins[(method, user, "tailscale" if ts else "public")] += 1
        if method == "publickey" and not ts:
            public_key_users[user] += 1
    # Failure breakdown since boot.
    fails = {"failed_password": collections.Counter(), "rejected": 0, "empty_user": 0, "other_failed": 0}
    for line in out.splitlines():
        mm = re.match(r"Failed password for (invalid user )?(.*?) from (\S+) port", line)
        if mm:
            fails["failed_password"][mm.group(3)] += 1
            continue
        if re.match(r"Invalid user\s* from ", line) or re.match(r"Invalid user\s*$", line):
            fails["empty_user"] += 1
            continue
        if re.search(r"not allowed because", line):
            fails["rejected"] += 1
    dormant = []
    for o in overrides:
        eff = g.get(o["key"])
        val = o["value"].lower()
        if o["key"] == "permitrootlogin":
            conflict = (val == "yes") != (eff == "yes")
        else:
            conflict = eff is not None and val != eff
        dormant.append({**o, "effective": eff, "dormant": conflict})
    return {
        "ports": ports or ["22"],
        "listen": sorted(set(l.split()[1] for l in out.splitlines() if l.startswith("listenaddress "))),
        "permit_root_login": g.get("permitrootlogin"),
        "password_authentication": g.get("passwordauthentication"),
        "pubkey_authentication": g.get("pubkeyauthentication"),
        "kbd_interactive": g.get("kbdinteractiveauthentication"),
        "allow_users": users,
        "max_auth_tries": g.get("maxauthtries"),
        "matches": exceptions,
        "overrides": dormant,
        "logins": [{"method": k[0], "user": k[1], "source": k[2], "count": v} for k, v in sorted(logins.items())],
        "public_key_logins": dict(public_key_users),
        "failed_passwords": sum(fails["failed_password"].values()),
        "failed_password_sources": [{"ip": ip, "count": n, "tailscale": ip.startswith("100.")} for ip, n in fails["failed_password"].most_common(5)],
        "rejected_disallowed": fails["rejected"],
        "empty_user_probes": fails["empty_user"],
    }


def pwd_users():
    import pwd
    names = []
    for p in pwd.getpwall():
        if p.pw_uid == 0 or 1000 <= p.pw_uid < 65534:
            names.append(p.pw_name)
    return names


def count_keys(path):
    n = 0
    for line in read_text(path).splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        toks = s.split()
        if any(t.startswith(KEY_TYPES) for t in toks[:3]):
            n += 1
    return n


def users_details():
    import grp
    import pwd
    groups = {}
    for g in grp.getgrall():
        groups[g.gr_name] = set(g.gr_mem)
    primary = {}
    for p in pwd.getpwall():
        try:
            primary.setdefault(grp.getgrgid(p.pw_gid).gr_name, set()).add(p.pw_name)
        except KeyError:
            pass
    sudo_members = groups.get("sudo", set()) | primary.get("sudo", set()) | groups.get("admin", set())
    docker_members = groups.get("docker", set()) | primary.get("docker", set())
    nopasswd = set()
    nopasswd_groups = set()
    sudo_files = ["/etc/sudoers"]
    try:
        sudo_files += sorted(os.path.join("/etc/sudoers.d", f) for f in os.listdir("/etc/sudoers.d")
                             if not f.startswith(".") and not f.endswith("~"))
    except OSError:
        pass
    for path in sudo_files:
        for raw in read_text(path).splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "NOPASSWD" not in line:
                continue
            who = line.split()[0]
            if who.startswith("%"):
                nopasswd_groups.add(who[1:])
            elif who.startswith("@"):
                continue
            else:
                nopasswd.add(who)
    for gname in nopasswd_groups:
        nopasswd |= groups.get(gname, set()) | primary.get(gname, set())
    rows = []
    for p in sorted(pwd.getpwall(), key=lambda p: p.pw_uid):
        if not (p.pw_uid == 0 or 1000 <= p.pw_uid < 65534):
            continue
        priv = []
        if p.pw_uid == 0:
            priv.append("Superuser")
        else:
            if p.pw_name in nopasswd:
                priv.append("Passwordless sudo")
            elif p.pw_name in sudo_members:
                priv.append("Sudo")
            if p.pw_name in docker_members:
                priv.append("Docker")
        kf = os.path.join(p.pw_dir, ".ssh", "authorized_keys")
        rows.append({
            "user": p.pw_name,
            "uid": p.pw_uid,
            "privileges": priv,
            "shell": p.pw_shell,
            "keys": count_keys(kf) if os.path.exists(kf) else 0,
            "keys_file": os.path.exists(kf),
        })
    return rows


def sessions_details():
    out = []
    seen = set()
    who, _ = run_out(["who", "-u"], timeout=5)
    for line in who.splitlines():
        f = line.split()
        if len(f) < 4:
            continue
        user, tty = f[0], f[1]
        host = ""
        m = re.search(r"\((.*)\)\s*$", line)
        if m:
            host = m.group(1)
        started = None
        idle = ""
        m2 = re.search(r"(\d{4}-\d\d-\d\d\s+\d\d:\d\d|[A-Z][a-z]{2}\s+\d+\s+\d\d:\d\d)\s*(\S*)", line[len(user) + len(tty):])
        if m2:
            stamp = " ".join(m2.group(1).split())
            idle = m2.group(2)
            try:
                if stamp[0].isdigit():
                    dt = datetime.datetime.strptime(stamp, "%Y-%m-%d %H:%M")
                else:
                    dt = datetime.datetime.strptime(str(datetime.datetime.now(datetime.timezone.utc).year) + " " + stamp, "%Y %b %d %H:%M")
                started = dt.replace(tzinfo=datetime.timezone.utc).timestamp()
            except ValueError:
                started = None
        seen.add((user, tty))
        out.append({"id": tty, "user": user, "service": "tmux" if host.startswith("tmux") else "terminal",
                    "remote": bool(host) and not host.startswith(("tmux", ":")),
                    "host": host, "started": started, "type": "tty", "tty": tty,
                    "state": "idle " + idle if idle and idle not in (".", "old") else "active", "source": "who"})
    txt, rc = run_out(["loginctl", "list-sessions", "--no-legend", "--no-pager"], timeout=5)
    if rc:
        return out
    for line in txt.splitlines():
        sid = line.split()[0] if line.split() else ""
        if not sid:
            continue
        info, _ = run_out(["loginctl", "show-session", sid, "-p", "Name", "-p", "Service", "-p", "Remote",
                           "-p", "RemoteHost", "-p", "Timestamp", "-p", "Type", "-p", "TTY", "-p", "State"], timeout=5)
        d = dict(l.split("=", 1) for l in info.splitlines() if "=" in l)
        started = None
        if d.get("Timestamp"):
            try:
                started = datetime.datetime.strptime(d["Timestamp"][4:], "%Y-%m-%d %H:%M:%S %Z").replace(
                    tzinfo=datetime.timezone.utc).timestamp()
            except ValueError:
                started = None
        if d.get("TTY") and (d.get("Name"), d.get("TTY")) in seen:
            continue
        out.append({
            "id": sid, "user": d.get("Name"), "service": d.get("Service"), "remote": d.get("Remote") == "yes",
            "host": d.get("RemoteHost", ""), "started": started, "type": d.get("Type"), "tty": d.get("TTY"),
            "state": d.get("State"),
        })
    return sorted(out, key=lambda s: s["started"] or 0)


def firewall_details():
    status, rc = run_out(["ufw", "status", "verbose"], timeout=8)
    active = "Status: active" in status
    rules = []
    for line in status.splitlines():
        m = re.match(r"^(\S+(?: \S+)*?)\s+(ALLOW|DENY|REJECT|LIMIT)(?: (IN|OUT|FWD))?\s+(.*?)(?:\s+#\s*(.*))?$", line)
        if m and not line.startswith("To "):
            rules.append({"to": m.group(1), "action": m.group(2), "direction": m.group(3) or "",
                          "from": m.group(4).strip(), "comment": m.group(5) or "", "v6": "(v6)" in line})
    defaults = {}
    for line in read_text("/etc/default/ufw").splitlines():
        m = re.match(r'DEFAULT_(INPUT|OUTPUT|FORWARD)_POLICY="?(\w+)"?', line.strip())
        if m:
            defaults[m.group(1).lower()] = {"DROP": "deny", "ACCEPT": "allow", "REJECT": "reject"}.get(m.group(2), m.group(2).lower())
    log_exists = os.path.exists("/var/log/ufw.log")
    rsys, _ = run_out(["journalctl", "-b", "--no-pager", "-o", "cat", "SYSLOG_IDENTIFIER=rsyslogd"], timeout=10)
    log_error = next((l for l in rsys.splitlines() if "ufw.log" in l and "error" in l), "")
    blocks, _ = run_out(["journalctl", "-k", "-b", "--no-pager", "-o", "cat", "-g", "UFW BLOCK"], timeout=10)
    blocked = sum(1 for l in blocks.splitlines() if "UFW BLOCK" in l)
    return {
        "active": active,
        "rules": rules,
        "defaults": defaults,
        "log_file": log_exists,
        "log_error": log_error[:200],
        "blocked_since_boot": blocked,
    }


def fail2ban_settings():
    status, rc = run_out(["fail2ban-client", "status"], timeout=8)
    if rc:
        return {"active": False, "jails": []}
    m = re.search(r"Jail list:\s*(.*)", status)
    jails = [j.strip() for j in m.group(1).split(",") if j.strip()] if m else []
    out = []
    for j in jails:
        vals = {}
        for k in ("bantime", "findtime", "maxretry"):
            v, r = run_out(["fail2ban-client", "get", j, k], timeout=5)
            try:
                vals[k] = int(float(v.strip()))
            except ValueError:
                vals[k] = None
        out.append({"jail": j, **vals})
    return {"active": True, "jails": out}


def unit_state(unit):
    out, _ = run_out(["systemctl", "show", unit, "-p", "ActiveState", "-p", "UnitFileState", "-p", "LoadState", "-p", "SubState"], timeout=5)
    return dict(l.split("=", 1) for l in out.splitlines() if "=" in l)


def services_details():
    running, _ = run_out(["systemctl", "list-units", "--type=service", "--state=running", "--no-legend", "--plain", "--no-pager"], timeout=8)
    state, _ = run_out(["systemctl", "is-system-running"], timeout=5)
    failed = []
    fl, _ = run_out(["systemctl", "list-units", "--failed", "--no-legend", "--plain", "--no-pager"], timeout=8)
    for line in fl.splitlines():
        unit = line.split()[0] if line.split() else ""
        if not unit:
            continue
        jl, _ = run_out(["journalctl", "-u", unit, "-b", "--no-pager", "-o", "cat", "-n", "30"], timeout=8)
        reason = ""
        for l in reversed(jl.splitlines()):
            if re.search(r"does not match|Failed to load|error|failed|cannot|No such", l, re.I) and "Failed to start" not in l and "Failed with result" not in l:
                reason = l.strip()
                break
        if not reason and unit.startswith("fwupd"):
            jl2, _ = run_out(["journalctl", "-u", "fwupd.service", "-b", "--no-pager", "-o", "cat", "-n", "30"], timeout=8)
            for l in reversed(jl2.splitlines()):
                if "does not match" in l or "Failed to load" in l:
                    reason = l.strip()
                    break
        if not reason:
            reason = "Unit failed"
        failed.append({"unit": unit, "reason": reason[:200]})
    watched = []
    for unit, label in (("docker", "Docker"), ("tailscaled", "Tailscale"), ("ssh", "SSH"), ("cron", "cron"), ("fail2ban", "fail2ban")):
        st = unit_state(unit)
        watched.append({"unit": unit, "label": label, "active": st.get("ActiveState"), "enabled": st.get("UnitFileState")})
    containers, images = None, None
    ids, rc = run_out(["docker", "ps", "-aq"], timeout=8)
    if rc == 0:
        containers = len([l for l in ids.splitlines() if l.strip()])
        im, rc2 = run_out(["docker", "images", "-q"], timeout=8)
        images = len(set(l for l in im.splitlines() if l.strip())) if rc2 == 0 else None
    apps = []
    for unit in ("solspotify", "discord-spotify-bot", "spotify-headless"):
        st = unit_state(unit)
        if st.get("LoadState") == "loaded":
            apps.append({"unit": unit, "active": st.get("ActiveState")})
    return {
        "running": len([l for l in running.splitlines() if l.strip()]),
        "system_state": state.strip(),
        "failed": failed,
        "watched": watched,
        "containers": containers,
        "images": images,
        "apps": apps,
    }


def kernel_version_key(v):
    return tuple(int(x) for x in re.findall(r"\d+", v))


def updates_details(prev_updates):
    sim, _ = run_out(["apt-get", "-s", "full-upgrade"], timeout=40)
    m = re.search(r"(\d+) upgraded, (\d+) newly installed, (\d+) to remove and (\d+) not upgraded", sim)
    full = {"upgraded": int(m.group(1)), "new": int(m.group(2)), "removed": int(m.group(3)), "held": int(m.group(4))} if m else None
    running = os.uname().release
    installed = sorted(set(re.findall(r"vmlinuz-(\S+)", " ".join(os.listdir("/boot")))), key=kernel_version_key)
    cand = ""
    for meta in ("linux-virtual", "linux-generic", "linux-image-virtual", "linux-image-generic"):
        pol, rc = run_out(["apt-cache", "policy", meta], timeout=10)
        if rc == 0 and "Installed:" in pol:
            c = re.search(r"Candidate:\s*(\S+)", pol)
            if c and c.group(1) != "(none)":
                cand = c.group(1)
                break
    cand_kernel = ""
    if cand:
        mm = re.match(r"(\d+\.\d+\.\d+-\d+)", cand)
        cand_kernel = mm.group(1) if mm else cand
    newest_installed = installed[-1] if installed else running
    new_kernel = ""
    if cand_kernel and kernel_version_key(cand_kernel) > kernel_version_key(running.split("-generic")[0] + "-" + (running.split("-")[1] if "-" in running else "0")):
        new_kernel = cand_kernel
    elif kernel_version_key(newest_installed) > kernel_version_key(running):
        new_kernel = newest_installed
    cfg, _ = run_out(["apt-config", "dump"], timeout=8)
    auto = re.search(r'APT::Periodic::Unattended-Upgrade "(\d+)"', cfg)
    reboot = re.search(r'Unattended-Upgrade::Automatic-Reboot "(\w+)"', cfg)
    rtime = re.search(r'Unattended-Upgrade::Automatic-Reboot-Time "([^"]+)"', cfg)
    timers, _ = run_out(["systemctl", "list-timers", "--all", "--no-pager", "--output=json"], timeout=8)
    next_upgrade = None
    try:
        for t in json.loads(timers or "[]"):
            if t.get("unit") == "apt-daily-upgrade.timer" and t.get("next"):
                next_upgrade = t["next"] / 1e6
    except ValueError:
        pass
    pkgs = (prev_updates or {}).get("packages") or []
    kernel_security = any(p.get("security") and p["name"].startswith("linux-") for p in pkgs)
    return {
        "full_upgrade": full,
        "running_kernel": running,
        "installed_kernels": installed,
        "candidate_kernel": cand_kernel,
        "new_kernel": new_kernel,
        "new_kernel_installed": bool(new_kernel) and any(k.startswith(new_kernel) for k in installed),
        "kernel_security": kernel_security,
        "auto_enabled": bool(auto and auto.group(1) != "0"),
        "auto_reboot": bool(reboot and reboot.group(1).lower() == "true"),
        "auto_reboot_time": rtime.group(1) if rtime else "",
        "server_timezone": time.strftime("%Z"),
        "next_upgrade": next_upgrade,
    }


def journal_details():
    out, rc = run_out(["journalctl", "-p", "err", "-b", "--no-pager", "-o", "json",
                       "--output-fields=SYSLOG_IDENTIFIER,_SYSTEMD_UNIT,MESSAGE,_COMM"], timeout=15)
    counts = collections.Counter()
    samples = {}
    total = 0
    sudo_pw = 0
    for line in out.splitlines():
        try:
            d = json.loads(line)
        except ValueError:
            continue
        total += 1
        ident = d.get("SYSLOG_IDENTIFIER") or d.get("_COMM") or d.get("_SYSTEMD_UNIT") or "unknown"
        msg = d.get("MESSAGE") if isinstance(d.get("MESSAGE"), str) else ""
        if ident == "sudo" and "password is required" in msg:
            sudo_pw += 1
        counts[ident] += 1
        samples.setdefault(ident, msg[:160])
    return {
        "errors_since_boot": total,
        "by_source": [{"source": k, "count": v, "sample": samples.get(k, "")} for k, v in counts.most_common(6)],
        "sudo_password_required": sudo_pw,
    }


TOOLS = [
    ("Node.js", ["node", "--version"], r"v?([\d.]+)"),
    ("Homebrew", ["brew", "--version"], r"Homebrew\s+(\S+)"),
    ("Python", ["python3", "--version"], r"Python\s+(\S+)"),
    ("Bun", ["bun", "--version"], r"([\d.]+)"),
    ("Go", ["go", "version"], r"go(\d+\.\d+[\d.]*)"),
    ("Crush", ["crush", "--version"], r"v?(\d+\.\d+[\d.]*)"),
    ("Docker", ["docker", "--version"], r"Docker version\s+(\S+?),"),
    ("Claude Code", ["claude", "--version"], r"(\d+\.\d+[\d.]*)"),
    ("Git", ["git", "--version"], r"git version\s+(\S+)"),
    ("Codex CLI", ["codex", "--version"], r"(\d+\.\d+[\d.]*)"),
    ("FFmpeg", ["ffmpeg", "-version"], r"ffmpeg version\s+(\S+)"),
    ("yt-dlp", ["yt-dlp", "--version"], r"(\d{4}\.\d+\.\d+\S*)"),
    ("tmux", ["tmux", "-V"], r"tmux\s+(\S+)"),
    ("OpenCode", ["opencode", "--version"], r"(\d+\.\d+[\d.]*)"),
    ("Tailscale", ["tailscale", "version"], r"(\d+\.\d+[\d.]*)"),
    ("Compose", ["docker", "compose", "version"], r"v?(\d+\.\d+[\d.]*)"),
]


def find_tool(cmd):
    import shutil
    p = shutil.which(cmd, path=TOOL_PATH)
    if p:
        return p
    for base in ("/home/linuxbrew/.linuxbrew/bin", "/usr/local/bin"):
        c = os.path.join(base, cmd)
        if os.path.exists(c):
            return c
    for home in ("/root",) + tuple(os.path.join("/home", h) for h in (os.listdir("/home") if os.path.isdir("/home") else [])):
        for sub in (".local/bin", ".bun/bin", ".cargo/bin"):
            c = os.path.join(home, sub, cmd)
            if os.path.exists(c):
                return c
    return None


def tooling_details():
    env = dict(ENV, PATH=TOOL_PATH, HOME="/tmp")
    out = []
    for label, args, pattern in TOOLS:
        path = find_tool(args[0])
        if label == "Python" and os.path.exists("/usr/bin/python3"):
            path = "/usr/bin/python3"
        if not path:
            out.append({"name": label, "installed": False, "version": ""})
            continue
        txt, rc = run_out([path] + args[1:], timeout=12, env=env)
        m = re.search(pattern, txt)
        out.append({"name": label, "installed": True, "version": m.group(1) if m else "installed", "path": path})
    return out


def provisioning_details():
    events = []
    log = read_text("/var/log/vps-bootstrap.log")
    stamps = re.findall(r"^===== (.+?) @ (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:[+-]\d\d:\d\d|Z)) =====", log, re.M)
    labels = {
        "bootstrap complete": "Bootstrap completed",
        "harden complete": "Hardening run completed",
        "tools complete": "Tools installation completed",
        "vps-bootstrap": "Bootstrap started",
    }
    for name, ts in stamps:
        t = parse_iso_utc(ts)
        if t and name in labels and name != "vps-bootstrap":
            events.append({"time": t, "label": labels[name]})
    for line in log.splitlines():
        m = re.match(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d) vps-finalize-lockdown: (.*)", line)
        if m:
            events.append({"time": parse_iso_utc(m.group(1)), "label": "Root SSH locked after maha key login" if "Locked root SSH" in m.group(2) else m.group(2)[:100]})
    marker = "/var/lib/vps/root-ssh-locked"
    if os.path.exists(marker) and not any("Root SSH locked" in e["label"] for e in events):
        events.append({"time": os.stat(marker).st_mtime, "label": "Root SSH locked (" + read_text(marker).strip()[:80] + ")"})
    # Keep the latest occurrence of each label.
    latest = {}
    for e in events:
        if e["time"]:
            latest[e["label"]] = e
    timeline = sorted(latest.values(), key=lambda e: e["time"])
    try:
        mode = oct(os.stat("/opt/vps").st_mode & 0o777)[2:]
    except OSError:
        mode = None
    packs = []
    try:
        packs = sorted(d for d in os.listdir("/opt/vps/skillpacks") if not d.startswith("."))
    except OSError:
        pass
    units = []
    ul, _ = run_out(["systemctl", "list-unit-files", "--no-legend", "--no-pager", "vps-*"], timeout=8)
    for line in ul.splitlines():
        f = line.split()
        if len(f) >= 2:
            units.append({"unit": f[0], "state": f[1]})
    expiry = ""
    desc, _ = run_out(["systemctl", "show", "vps-fail2ban-allowlist.service", "-p", "Description"], timeout=5)
    m = re.search(r"(\d{4}-\d\d-\d\d)", desc)
    if m:
        expiry = m.group(1)
    warns = []
    if re.search(r"SSH listener fallback", log):
        warns.append("SSH listener fallback recorded during hardening")
    if "pi-roam user.service not enabled" in log or "pi-roam user service not enabled" in log:
        warns.append("pi-roam user service not enabled")
    return {
        "present": bool(log) or os.path.isdir("/var/lib/vps"),
        "timeline": timeline,
        "opt_vps_mode": mode,
        "skillpacks": packs,
        "units": units,
        "allowlist_expiry": expiry,
        "warnings": warns,
        "root_locked_marker": os.path.exists(marker),
    }


def details(prev, updates_data):
    old = prev.get("details") or {}
    if old.get("data") and not old.get("error") and time.time() - (old["data"].get("checked") or 0) < DETAILS_INTERVAL:
        return old
    result = {"checked": time.time()}
    parts = {
        "platform": platform_details,
        "ssh": ssh_details,
        "users": users_details,
        "sessions": sessions_details,
        "firewall": firewall_details,
        "fail2ban": fail2ban_settings,
        "services": services_details,
        "updates": lambda: updates_details(updates_data),
        "journal": journal_details,
        "tooling": tooling_details,
        "provisioning": provisioning_details,
    }
    errors = {}
    old_data = old.get("data") or {}
    for name, fn in parts.items():
        try:
            result[name] = fn()
        except Exception as e:
            errors[name] = f"{type(e).__name__}: {e}"[:200]
            result[name] = old_data.get(name)
    if errors:
        result["errors"] = errors
    return {"data": result, "time": time.time()}


def refresh_sessions(details_entry):
    """Sessions change quickly; refresh them on every collector run."""
    data = (details_entry or {}).get("data")
    if not isinstance(data, dict):
        return details_entry
    try:
        data = dict(data)
        data["sessions"] = sessions_details()
        return {**details_entry, "data": data}
    except Exception:
        return details_entry

# ---------------------------------------------------------------------------
# User activity and sessions (refreshed on every collector run, ~15 s)
# ---------------------------------------------------------------------------

ACTIVITY_STATE = "/run/vps-dashboard/activity-state.json"
DNS_CACHE = {}
WHOIS_CACHE = {}
IDLE_LONG_SECONDS = 3600
NOLOGIN_SHELLS = ("nologin", "false", "sync", "shutdown", "halt")


def ip_class(ip):
    import ipaddress
    if not ip:
        return "local"
    if ip.startswith("tmux") or ip.startswith(":"):
        return "local"
    try:
        a = ipaddress.ip_address(ip)
    except ValueError:
        return "local"
    if a.is_loopback:
        return "local"
    if a in ipaddress.ip_network("100.64.0.0/10") or a in ipaddress.ip_network("fd7a:115c:a1e0::/48"):
        return "tailscale"
    if a.is_private or a.is_link_local:
        return "local"
    return "public"


def ip_owner(ip):
    cls = ip_class(ip)
    if cls == "tailscale":
        if ip not in WHOIS_CACHE:
            out, rc = run_out(["tailscale", "whois", "--json", ip], timeout=4)
            name = ""
            if rc == 0:
                try:
                    d = json.loads(out)
                    name = ((d.get("Node") or {}).get("Name") or "").rstrip(".")
                except ValueError:
                    name = ""
            WHOIS_CACHE[ip] = name
        return WHOIS_CACHE[ip]
    if cls == "public":
        if ip not in DNS_CACHE:
            import socket
            old = socket.getdefaulttimeout()
            socket.setdefaulttimeout(1.5)
            try:
                name = socket.gethostbyaddr(ip)[0]
            except (OSError, socket.herror, socket.gaierror):
                name = ""
            finally:
                socket.setdefaulttimeout(old)
            DNS_CACHE[ip] = "" if name == ip else name
        return DNS_CACHE[ip]
    return ""


def read_procs():
    procs = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        st = read_text(f"/proc/{pid}/stat")
        if not st:
            continue
        try:
            right = st.rindex(")")
            f = st[right + 2:].split()
            status = read_text(f"/proc/{pid}/status")
            uid = int(re.search(r"^Uid:\s+(\d+)", status, re.M).group(1))
            cmd = read_text(f"/proc/{pid}/cmdline").replace("\0", " ").strip() or "[" + st[st.index("(") + 1:right] + "]"
            procs[pid] = {
                "pid": pid, "ppid": int(f[1]), "tty_nr": int(f[4]), "tpgid": int(f[5]),
                "pgrp": int(f[2]), "uid": uid, "cmd": cmd[:160],
                "start_ticks": int(f[19]),
            }
        except (ValueError, IndexError, AttributeError):
            continue
    return procs


def tty_name_from_nr(nr):
    major = (nr >> 8) & 0xfff
    minor = (nr & 0xff) | ((nr >> 12) & 0xfff00)
    if major == 136:
        return f"pts/{minor}"
    if major == 4:
        return f"tty{minor}" if minor < 64 else f"ttyS{minor - 64}"
    return ""


def user_name(uid):
    import pwd
    try:
        return pwd.getpwuid(uid).pw_name
    except KeyError:
        return str(uid)


def descendants(procs, root):
    kids = {}
    for p in procs.values():
        kids.setdefault(p["ppid"], []).append(p["pid"])
    out, stack = [], [root]
    while stack:
        cur = stack.pop()
        for c in sorted(kids.get(cur, [])):
            if c in procs and c not in out:
                out.append(c)
                stack.append(c)
    return out


def parse_idle(s):
    s = (s or "").strip()
    if s in ("", "."):
        return 0
    if s == "old":
        return 86400 * 2
    try:
        if "days" in s or s.endswith("d"):
            return int(re.match(r"(\d+)", s).group(1)) * 86400
        if ":" in s:
            parts = [int(x) for x in s.rstrip("m").split(":")]
            if len(parts) == 2:
                return parts[0] * 3600 + parts[1] * 60 if s.endswith("m") else parts[0] * 60 + parts[1]
        if s.endswith("s"):
            return int(float(s[:-1]))
    except (ValueError, AttributeError):
        pass
    return None


def parse_who_time(line, offset):
    m = re.search(r"(\d{4}-\d\d-\d\d\s+\d\d:\d\d|[A-Z][a-z]{2}\s+\d+\s+\d\d:\d\d)\s*(\S*)", line[offset:])
    if not m:
        return None, ""
    stamp = " ".join(m.group(1).split())
    try:
        if stamp[0].isdigit():
            dt = datetime.datetime.strptime(stamp, "%Y-%m-%d %H:%M")
        else:
            dt = datetime.datetime.strptime(str(datetime.datetime.now(datetime.timezone.utc).year) + " " + stamp, "%Y %b %d %H:%M")
        return dt.replace(tzinfo=datetime.timezone.utc).timestamp(), m.group(2)
    except ValueError:
        return None, m.group(2)


def live_sessions():
    procs = read_procs()
    sessions = []
    # loginctl sessions
    login_by_leader = {}
    txt, rc = run_out(["loginctl", "list-sessions", "--no-legend", "--no-pager"], timeout=5)
    logind = []
    if rc == 0:
        for line in txt.splitlines():
            sid = line.split()[0] if line.split() else ""
            if not sid:
                continue
            info, _ = run_out(["loginctl", "show-session", sid, "-p", "Name", "-p", "Service", "-p", "Remote",
                               "-p", "RemoteHost", "-p", "Timestamp", "-p", "Type", "-p", "TTY", "-p", "State",
                               "-p", "Leader", "-p", "Class"], timeout=5)
            d = dict(l.split("=", 1) for l in info.splitlines() if "=" in l)
            started = None
            if d.get("Timestamp"):
                try:
                    started = datetime.datetime.strptime(d["Timestamp"][4:], "%Y-%m-%d %H:%M:%S %Z").replace(
                        tzinfo=datetime.timezone.utc).timestamp()
                except ValueError:
                    started = None
            d["id"] = sid
            d["started"] = started
            logind.append(d)
            if d.get("Leader"):
                login_by_leader[int(d["Leader"])] = d

    # terminal sessions from who -u
    ttys_seen = set()
    who, _ = run_out(["who", "-u"], timeout=5)
    for line in who.splitlines():
        f = line.split()
        if len(f) < 3:
            continue
        user, tty = f[0], f[1]
        host = ""
        m = re.search(r"\((.*)\)\s*$", line)
        if m:
            host = m.group(1)
        started, idle = parse_who_time(line, len(line) - len(line.lstrip()) + len(user) + 1)
        pid = None
        pm = re.search(r"\s(\d+)\s+\(", line)
        if pm:
            pid = int(pm.group(1))
        ttys_seen.add(tty)
        sessions.append({"user": user, "tty": tty, "host": host, "started": started,
                         "idle_seconds": parse_idle(idle), "who_pid": pid, "kind": "terminal"})

    # ssh sessions without a terminal (remote commands), from logind
    for d in logind:
        if d.get("TTY"):
            continue
        if d.get("Service") != "sshd":
            continue
        leader = int(d.get("Leader") or 0)
        if leader and leader not in procs:
            continue
        sessions.append({"user": d.get("Name"), "tty": "", "host": d.get("RemoteHost", ""),
                         "started": d.get("started"), "idle_seconds": None, "who_pid": leader,
                         "kind": "command", "logind": d})

    out = []
    for s in sessions:
        tty = s["tty"]
        host = s["host"] or ""
        leader = None
        logind_id = None
        service = ""
        state = "active"
        if s.get("logind"):
            leader = int(s["logind"].get("Leader") or 0) or None
            logind_id = s["logind"]["id"]
            service = s["logind"].get("Service", "")
            state = s["logind"].get("State", "active")
        elif s.get("who_pid"):
            # who reports the session leader pid for ssh sessions.
            cand = s["who_pid"]
            leader = cand if cand in procs else None
        # Match a logind session by leader or tty.
        for d in logind:
            if logind_id:
                break
            if (leader and str(leader) == d.get("Leader")) or (tty and d.get("TTY") == tty):
                logind_id = d["id"]
                service = d.get("Service", "")
                state = d.get("State", state)
                if not host:
                    host = d.get("RemoteHost", "")
                if not leader and d.get("Leader"):
                    leader = int(d["Leader"])
        # tmux panes: find the tmux server and its client/session origin.
        tmux = host.startswith("tmux")
        if tmux and not leader:
            tm = re.match(r"tmux\((\d+)\)", host)
            leader = int(tm.group(1)) if tm else None
        tree = []
        fg = ""
        uses_sudo = False
        root_procs = False
        if tty:
            on_tty = [p for p in procs.values() if tty_name_from_nr(p["tty_nr"]) == tty]
            on_tty.sort(key=lambda p: p["start_ticks"])
            for p in on_tty:
                if p["tpgid"] > 0 and p["pgrp"] == p["tpgid"] and not fg:
                    fg = p["cmd"]
                tree.append({"pid": p["pid"], "user": user_name(p["uid"]), "cmd": p["cmd"]})
                if p["uid"] == 0:
                    root_procs = True
                if p["cmd"].startswith("sudo") or "/sudo " in p["cmd"][:20]:
                    uses_sudo = True
            if not leader and on_tty:
                leader = on_tty[0]["pid"]
        elif leader and leader in procs:
            for pid in [leader] + descendants(procs, leader):
                p = procs.get(pid)
                if not p:
                    continue
                tree.append({"pid": pid, "user": user_name(p["uid"]), "cmd": p["cmd"]})
                if p["uid"] == 0 and pid != leader:
                    root_procs = True
            for t in tree:
                if t["cmd"].startswith("sudo") or t["cmd"].startswith("/usr/bin/sudo"):
                    uses_sudo = True
            kids = [t for t in tree if t["pid"] != leader and "[priv]" not in t["cmd"]]
            fg = kids[-1]["cmd"] if kids else (procs[leader]["cmd"] if leader in procs else "")
        if tmux and leader and leader in procs and not any(t["pid"] == leader for t in tree):
            tree.insert(0, {"pid": leader, "user": user_name(procs[leader]["uid"]), "cmd": procs[leader]["cmd"]})

        if tmux:
            stype = "tmux"
        elif service == "sshd" or (leader and leader in procs and "sshd" in procs[leader]["cmd"]):
            stype = "SSH" + (" (no TTY)" if not tty else "")
        elif tty.startswith("tty") and not tty.startswith("ttyS"):
            stype = "console"
        elif tty.startswith("ttyS"):
            stype = "serial console"
        elif service in ("xrdp-sesman", "xrdp"):
            stype = "RDP"
        else:
            stype = service or "terminal"
        if re.search(r"vnc|x11vnc", " ".join(t["cmd"] for t in tree), re.I):
            stype = "VNC"

        src_host = host
        if tmux:
            src_host = ""
        cls = "local" if (tmux or not src_host) else ip_class(src_host)
        terminate = []
        if logind_id:
            terminate.append(f"sudo loginctl terminate-session {logind_id}")
        if tty and re.match(r"^(pts/\d+|tty\d+)$", tty):
            terminate.append(f"sudo pkill -KILL -t {tty}")
        elif leader and not logind_id:
            terminate.append(f"sudo kill -TERM {leader}")
        out.append({
            "user": s["user"],
            "tty": tty,
            "type": stype,
            "source": src_host,
            "source_class": cls,
            "source_owner": ip_owner(src_host) if src_host else ("tmux server" if tmux else ""),
            "started": s["started"],
            "idle_seconds": s["idle_seconds"],
            "leader": leader,
            "logind_id": logind_id,
            "state": state,
            "foreground": fg,
            "tree": tree[:8],
            "root": s["user"] == "root" or (root_procs and s["user"] == "root"),
            "uses_sudo": uses_sudo,
            "terminate": terminate,
        })
    out.sort(key=lambda x: x["started"] or 0)
    seen = collections.Counter()
    for s in out:
        base = anchor_id("act-session", "|".join(str(s.get(k) or "") for k in
                         ("user", "tty", "type", "logind_id", "leader", "started")))
        seen[base] += 1
        s["anchor"] = base if seen[base] == 1 else f"{base}-{seen[base]}"
    return out


def accounts():
    import grp
    import pwd
    status = {}
    out, rc = run_out(["passwd", "-S", "-a"], timeout=8)
    if rc == 0:
        for line in out.splitlines():
            f = line.split()
            if len(f) >= 3:
                status[f[0]] = {"P": "set", "L": "locked", "NP": "none"}.get(f[1], f[1])
    last = {}
    ll, rc = run_out(["lastlog"], timeout=8)
    if rc == 0:
        for line in ll.splitlines()[1:]:
            if "Never logged in" in line:
                continue
            m = re.match(r"(\S+)\s+(\S+)\s+(\S+)\s+([A-Z][a-z]{2} [A-Z][a-z]{2}\s+\d+ \d\d:\d\d:\d\d [+-]\d{4} \d{4})", line)
            if m:
                try:
                    ts = datetime.datetime.strptime(m.group(4), "%a %b %d %H:%M:%S %z %Y").timestamp()
                except ValueError:
                    ts = None
                last[m.group(1)] = {"tty": m.group(2), "from": m.group(3), "time": ts}
    rows = []
    for p in sorted(pwd.getpwall(), key=lambda p: p.pw_uid):
        login_shell = not p.pw_shell.endswith(NOLOGIN_SHELLS)
        if not (p.pw_uid == 0 or p.pw_uid >= 1000 or login_shell):
            continue
        if p.pw_uid == 65534:
            continue
        try:
            groups = sorted(g.gr_name for g in grp.getgrall() if p.pw_name in g.gr_mem)
            primary = grp.getgrgid(p.pw_gid).gr_name
            if primary not in groups:
                groups.insert(0, primary)
        except KeyError:
            groups = []
        created = None
        try:
            st = os.stat(p.pw_dir)
            created = getattr(st, "st_birthtime", None) or None
            if created is None:
                sx, _ = run_out(["stat", "-c", "%W", p.pw_dir], timeout=4)
                try:
                    w = int(sx.strip())
                    created = float(w) if w > 0 else None
                except ValueError:
                    created = None
        except OSError:
            pass
        kf = os.path.join(p.pw_dir, ".ssh", "authorized_keys")
        rows.append({
            "user": p.pw_name, "uid": p.pw_uid, "shell": p.pw_shell, "home": p.pw_dir,
            "groups": groups, "password": status.get(p.pw_name, "unknown"),
            "keys": count_keys(kf) if os.path.exists(kf) else 0,
            "created": created, "last_login": last.get(p.pw_name),
            "login_shell": login_shell,
        })
    return rows


def sudo_privileges(rows):
    priv = {u["user"]: u["privileges"] for u in users_details()}
    for r in rows:
        r["privileges"] = priv.get(r["user"], [])
    return rows


AUTH_HASH_FILE = "/etc/vps-dashboard/auth"
_PW_CHECK = {}


PW_CACHE_FILE = "/run/vps-dashboard/redact-cache.json"
_PW_CACHE_LOADED = False


def _cache_key(token):
    import hashlib
    import hmac
    global _PW_CACHE_LOADED
    if not _PW_CACHE_LOADED:
        _PW_CACHE_LOADED = True
        try:
            with open(PW_CACHE_FILE, encoding="utf-8") as f:
                _PW_CHECK.update(json.load(f))
        except (OSError, ValueError):
            pass
    try:
        with open("/etc/vps-dashboard/session.key", "rb") as f:
            secret = f.read().strip()
    except OSError:
        secret = b"vps-dashboard"
    return hmac.new(secret or b"vps-dashboard", token.encode("utf-8"), hashlib.sha256).hexdigest()


def _save_pw_cache():
    try:
        with open(PW_CACHE_FILE, "w", encoding="utf-8") as f:
            json.dump(_PW_CHECK, f)
        os.chmod(PW_CACHE_FILE, 0o600)
    except OSError:
        pass


def _is_dashboard_password(token):
    """True if token equals the dashboard password, checked against the stored scrypt hash."""
    key = _cache_key(token)
    if key in _PW_CHECK:
        return _PW_CHECK[key]
    token_key = key
    ok = False
    try:
        import base64
        import hashlib
        with open(AUTH_HASH_FILE, encoding="utf-8") as f:
            rec = json.load(f)
        if rec.get("algo") == "scrypt":
            got = hashlib.scrypt(token.encode("utf-8"), salt=base64.b64decode(rec["salt"]), n=int(rec["n"]),
                                 r=int(rec["r"]), p=int(rec["p"]), dklen=32, maxmem=128 * 1024 * 1024)
            ok = hmac_compare(got, base64.b64decode(rec["hash"]))
    except (OSError, ValueError, KeyError):
        ok = False
    if len(_PW_CHECK) > 20000:
        _PW_CHECK.clear()
    _PW_CHECK[token_key] = ok
    _save_pw_cache()
    return ok


def hmac_compare(a, b):
    import hmac
    return hmac.compare_digest(a, b)


def redact(cmd):
    cmd = re.sub(r"(?i)(password|passwd|token|secret|api[_-]?key)\s*[=:]\s*\S+", r"\1=<redacted>", cmd)
    # Hide the dashboard password if someone typed it on a command line (e.g. grep or chpasswd).
    parts = re.split(r"([^A-Za-z0-9_@#%^&+=.-]+)", cmd)
    changed = False
    for i, part in enumerate(parts):
        if len(part) >= 6 and not part.startswith("/") and _is_dashboard_password(part):
            parts[i] = "<redacted>"
            changed = True
        elif len(part) >= 6:
            for sub in re.findall(r"[A-Za-z0-9_@#%^&+=.-]{6,}", part):
                if sub != part and _is_dashboard_password(sub):
                    parts[i] = parts[i].replace(sub, "<redacted>")
    return "".join(parts)[:180]


_AUTH_DATA = {}


def anchor_id(prefix, value):
    import hashlib
    return prefix + "-" + hashlib.sha256(str(value).encode("utf-8")).hexdigest()[:12]


def reverse_dns(ip):
    import socket
    key = "ptr:" + str(ip)
    if key not in DNS_CACHE:
        name = ""
        try:
            # gethostbyaddr can block beyond the socket timeout; bound the wait.
            import threading
            answer = []

            def lookup():
                try:
                    answer.append(socket.gethostbyaddr(ip)[0])
                except OSError:
                    pass

            th = threading.Thread(target=lookup, daemon=True)
            th.start()
            th.join(1.5)
            if answer and answer[0] != ip:
                name = answer[0]
        except (OSError, ValueError):
            name = ""
        DNS_CACHE[key] = name
    return DNS_CACHE[key]


# Persist reverse DNS for password logins across collector processes.
def persist_password_dns(password_logins, previous):
    old = {(p.get("id")): p for p in previous if isinstance(p, dict)}
    for p in password_logins:
        prev = old.get(p["id"]) or {}
        if prev.get("ip") == p["ip"] and (prev.get("reverse_dns") or prev.get("dns_checked")):
            p["reverse_dns"] = prev.get("reverse_dns", "")
        else:
            p["reverse_dns"] = reverse_dns(p["ip"])
        p["dns_checked"] = True
        if not p["reverse_dns"] and p["source_class"] == "tailscale":
            p["source_owner"] = ip_owner(p["ip"])


def activity_timeline(limit=40):
    global _AUTH_DATA
    import hashlib
    _AUTH_DATA = {}
    events = []
    records = []
    out, rc = run_out(["journalctl", "-b", "--no-pager", "-o", "json",
                       "--output-fields=MESSAGE,SYSLOG_IDENTIFIER,_COMM,_PID,SESSION_ID,LEADER,_SYSTEMD_SESSION",
                       "SYSLOG_IDENTIFIER=sshd", "SYSLOG_IDENTIFIER=sshd-session", "+", "_COMM=sudo", "+", "_COMM=su",
                       "+", "SYSLOG_IDENTIFIER=systemd-logind"], timeout=20)
    for line in out.splitlines():
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if isinstance(d, dict) and isinstance(d.get("MESSAGE"), str):
            records.append(d)
    if rc and not records and out.strip():
        raise RuntimeError("journalctl could not read activity logs")
    records.sort(key=lambda d: int(d.get("__REALTIME_TIMESTAMP", "0")))

    logins = []
    by_connection = collections.defaultdict(list)
    failures_by_ip = collections.defaultdict(list)
    logind_sessions = {}

    def end_login(login, ts, pid):
        if login is None:
            return
        if login.get("_logout") is None:
            login["_logout"] = ts
        if pid and pid != login.get("pid") and pid not in login["_related"]:
            login["_related"].append(pid)

    def find_login(predicate):
        for login in reversed(logins):
            if predicate(login):
                return login
        return None

    for d in records:
        msg = d["MESSAGE"]
        ts = int(d.get("__REALTIME_TIMESTAMP", "0")) / 1e6
        ident = d.get("SYSLOG_IDENTIFIER") or d.get("_COMM") or ""
        pid = str(d.get("_PID") or "")
        pid = pid if pid.isdigit() else ""

        if ident == "systemd-logind" or (not ident and d.get("_COMM") == "systemd-logind"):
            m = re.match(r"New session (\S+) of user (.+?)(?: with UID \d+)?\.?$", msg)
            if m:
                sid = m.group(1)
                leader = str(d.get("LEADER") or "")
                login = None
                if leader:
                    login = find_login(lambda l: l["pid"] == leader and l["user"] == m.group(2)
                                       and l["_closed"] is None and not l.get("session_id"))
                if login is None:
                    # OpenSSH can register a child process as the logind leader.
                    cand = find_login(lambda l: l["user"] == m.group(2) and l["_closed"] is None
                                      and not l.get("session_id") and 0 <= ts - l["time"] <= 5)
                    login = cand
                if login is not None:
                    login["session_id"] = sid
                    logind_sessions[sid] = login
            continue

        m = re.match(r"Accepted (\S+) for (\S+) from (\S+) port (\d+) ssh2(?:: (\S+) (\S+))?", msg)
        if m:
            eid = "login-" + (pid or "0") + "-" + str(d.get("__REALTIME_TIMESTAMP", "0"))
            e = {"id": eid, "time": ts, "kind": "login", "user": m.group(2), "method": m.group(1),
                 "ip": m.group(3), "fingerprint": (m.group(6) or "")[:60],
                 "key_type": m.group(5) or "", "pid": pid, "port": m.group(4), "session_id": None,
                 "ssh_identifier": ident if ident in ("sshd", "sshd-session") else "sshd",
                 "source_class": ip_class(m.group(3)), "_logout": None, "_closed": None, "_related": []}
            previous_failures = failures_by_ip.pop(m.group(3), [])
            if previous_failures:
                e["previous_failures"] = len(previous_failures)
            reasons = []
            if e["method"] == "password" or e["method"].startswith("keyboard-interactive"):
                reasons.append("password")
            if e["user"] == "root":
                reasons.append("root")
            if e["source_class"] == "public":
                reasons.append("public IP")
            if previous_failures:
                reasons.append("failed then succeeded")
            if reasons:
                e["security"] = reasons
            events.append(e)
            logins.append(e)
            by_connection[(e["ip"], e["port"])].append(e)
            continue

        # Record the end of accepted connections, including lines from the child sshd process.
        end = None
        if "[preauth]" not in msg and ident in ("sshd", "sshd-session"):
            end = re.match(r"(?:Received disconnect from|Connection reset by|Connection closed by) (\S+) port (\d+)", msg)
            if not end:
                dm = re.match(r"(?:Disconnected from|Connection closed by|Connection reset by) (?:user )?(\S+) (\S+) port (\d+)", msg)
                if dm:
                    candidates = by_connection.get((dm.group(2), dm.group(3)), [])
                    candidates = [l for l in candidates if l["user"] == dm.group(1) and l["time"] <= ts]
                    if candidates:
                        target = candidates[-1]
                        # A reused client port must not close a newer connection through an old PID.
                        end_login(target, ts, pid) if (target["_closed"] is None or ts - target["_closed"] < 5) else None
            else:
                candidates = by_connection.get((end.group(1), end.group(2)), [])
                candidates = [l for l in candidates if l["time"] <= ts]
                if candidates:
                    target = candidates[-1]
                    if target["_closed"] is None or ts - target["_closed"] < 5:
                        end_login(target, ts, pid)
            pm = re.match(r"pam_unix\(sshd:session\): session closed for user (\S+)", msg)
            if pm:
                target = find_login(lambda l: l["pid"] == pid and l["user"] == pm.group(1) and l["_closed"] is None)
                if target:
                    end_login(target, ts, pid)
                    target["_closed"] = ts
            sid = d.get("_SYSTEMD_SESSION")
            if sid and pid and sid in logind_sessions:
                linked = logind_sessions[sid]
                if pid != linked["pid"] and (linked["_closed"] is None or ts <= linked["_closed"] + 5):
                    if pid not in linked["_related"]:
                        linked["_related"].append(pid)

        m = re.match(r"Disconnected from (?:user |authenticating user )?(\S+) (\S+) port (\d+)", msg)
        if m:
            candidates = [l for l in by_connection.get((m.group(2), m.group(3)), []) if l["user"] == m.group(1)]
            ev = {"time": ts, "kind": "logout", "user": m.group(1), "ip": m.group(2)}
            if candidates:
                ev["login_id"] = candidates[-1]["id"]
            events.append(ev)
            continue
        parsed = parse_ssh(msg)
        if parsed:
            events.append({"time": ts, "kind": "failed", "user": parsed["user"], "ip": parsed["ip"], "reason": parsed["reason"]})
            connection = pid or str(ts)
            if parsed["reason"] != "Closed during authentication" and connection not in failures_by_ip[parsed["ip"]]:
                failures_by_ip[parsed["ip"]].append(connection)
            continue
        if ident == "sudo":
            m = re.match(r"\s*(\S+)\s+:\s+(.*COMMAND=.*)", msg, re.S)
            if m:
                cmd = m.group(2).split("COMMAND=", 1)[1]
                tgt = re.search(r"USER=(\S+)", m.group(2))
                events.append({"time": ts, "kind": "sudo", "user": m.group(1), "target": tgt.group(1) if tgt else "root",
                               "command": redact(cmd),
                               "_sudo_key": hashlib.sha256(cmd.encode("utf-8")).hexdigest()})
                continue
            m = re.match(r"\s*(\S+)\s+:\s+(\d+) incorrect password attempts?", msg)
            if m:
                events.append({"time": ts, "kind": "sudo_failed", "user": m.group(1)})
                continue
            if "a password is required" in msg:
                m = re.match(r"\s*(\S+)\s+:", msg)
                events.append({"time": ts, "kind": "sudo_failed", "user": m.group(1) if m else "?", "reason": "password required"})
                continue
        if ident == "su" or d.get("_COMM") == "su":
            m = re.match(r"\(to (\S+)\) (\S+) on", msg)
            if m:
                ev = {"time": ts, "kind": "su", "target": m.group(1), "user": m.group(2), "_pid": pid}
                if ev["target"] == "root":
                    ev["security"] = ["su to root"]
                events.append(ev)
                continue
            m = re.match(r"pam_unix\(su(?:-l)?:session\): session opened for user ([^(\s]+)(?:\(uid=\d+\))? by ([^(\s]+)", msg)
            if m and m.group(1) == "root":
                duplicate = any(e["kind"] == "su" and e.get("_pid") == pid and e.get("target") == "root"
                                and abs(ts - e["time"]) < 10 for e in events[-50:])
                if not duplicate:
                    events.append({"time": ts, "kind": "su", "target": "root", "user": m.group(2),
                                   "security": ["su to root"], "_pid": pid})

    events.sort(key=lambda e: e["time"])

    # Collapse repeated identical failures from the same IP.
    collapsed = []
    for e in events:
        if e["kind"] == "failed" and collapsed and collapsed[-1]["kind"] == "failed" and \
                collapsed[-1].get("ip") == e.get("ip") and collapsed[-1].get("user") == e.get("user") and \
                e["time"] - collapsed[-1]["time"] < 120:
            collapsed[-1]["count"] = collapsed[-1].get("count", 1) + 1
            continue
        collapsed.append(e)

    # Collapse repeated sudo commands by the same user and target, keeping the latest occurrence.
    sudo_groups = {}
    timeline = []
    for e in reversed(collapsed):
        if e["kind"] == "sudo":
            key = (e["user"], e["target"], e.pop("_sudo_key", e["command"]))
            if key in sudo_groups:
                g = sudo_groups[key]
                g["count"] = g.get("count", 1) + 1
                g["first_time"] = e["time"]
                continue
            sudo_groups[key] = e
        e.pop("_pid", None)
        timeline.append(e)

    def retain(newest, cap):
        return [e for i, e in enumerate(newest) if i < cap or e.get("security")]

    recent_logins = retain(logins[::-1], 15)
    _AUTH_DATA = {"logins": logins, "available": True}
    return retain(timeline, limit), recent_logins


def complete_password_logins(logins, sessions, previous):
    procs = read_procs()
    now = time.time()
    boot = boot_time()
    import os as _os
    ticks = _os.sysconf("SC_CLK_TCK")
    live_ids = {str(s.get("logind_id")) for s in sessions if s.get("logind_id")}
    rows = []
    for l in logins:
        if not (l["method"] == "password" or l["method"].startswith("keyboard-interactive")):
            continue
        pid = l.get("pid") or ""
        logout = l.get("_logout")
        alive = False
        for p in [pid] + list(l.get("_related") or []):
            if not p:
                continue
            proc = procs.get(int(p))
            if proc and "sshd" in proc["cmd"]:
                started = boot + proc["start_ticks"] / ticks
                if started <= l["time"] + 30 and (p != pid or started >= 0):
                    alive = True
        if l.get("session_id") and str(l["session_id"]) in live_ids:
            alive = True
        if logout is not None:
            state = "closed"
        elif alive:
            state = "open"
        else:
            state = "unknown"
        ident = l.get("ssh_identifier") or "sshd"
        pids = [p for p in [pid] + list(l.get("_related") or []) if p.isdigit()]
        command = ""
        if len(pids) == 1:
            command = f'sudo journalctl -b _COMM={ident} -o short-iso | grep -E "{ident}\\[{pids[0]}\\]"'
        elif pids:
            command = f'sudo journalctl -b _COMM={ident} -o short-iso | grep -E "{ident}\\[({"|".join(pids)})\\]"'
        rows.append({
            "id": l["id"], "anchor": "pw-" + l["id"], "time": l["time"], "user": l["user"], "ip": l["ip"],
            "source_class": l["source_class"], "logout": logout, "state": state,
            "duration": max(0, (logout if logout is not None else now) - l["time"]) if state != "unknown" else None,
            "pid": pid, "session_id": l.get("session_id"), "method": l["method"], "journal_command": command,
        })
    persist_password_dns(rows, previous)
    return rows


def attach_last_auth(accounts_rows, logins):
    for a in accounts_rows:
        mine = [l for l in logins if l["user"] == a["user"]]
        if not mine:
            continue

        def auth(l):
            return {k: l.get(k) for k in ("id", "time", "method", "key_type", "fingerprint", "ip", "source_class")}

        a["latest_ssh_login"] = auth(mine[-1])
        last = a.get("last_login")
        if last and last.get("time"):
            candidates = [l for l in mine if -5 <= last["time"] - l["time"] <= 120 and
                          (not last.get("from") or last.get("from") == l.get("ip"))]
            if candidates:
                best = min(candidates, key=lambda l: abs(last["time"] - l["time"]))
                last["auth"] = auth(best)
            elif str(last.get("from") or "").startswith("tmux"):
                last["auth"] = {"method": "tmux"}


def last_records(limit=12):
    out, rc = run_out(["last", "-n", str(limit), "-F", "-w"], timeout=8)
    rows = []
    if rc:
        return rows
    for line in out.splitlines():
        if not line.strip() or line.startswith(("wtmp begins", "reboot", "shutdown")):
            if line.startswith("reboot"):
                m = re.search(r"([A-Z][a-z]{2} [A-Z][a-z]{2}\s+\d+ \d\d:\d\d:\d\d \d{4})", line)
                if m:
                    rows.append({"user": "reboot", "tty": "", "from": "", "login": datetime.datetime.strptime(" ".join(m.group(1).split()), "%a %b %d %H:%M:%S %Y").replace(tzinfo=datetime.timezone.utc).timestamp(), "status": "boot"})
            continue
        f = line.split()
        if len(f) < 6:
            continue
        m = re.search(r"([A-Z][a-z]{2} [A-Z][a-z]{2}\s+\d+ \d\d:\d\d:\d\d \d{4})\s*(.*)", line)
        login = None
        rest = ""
        if m:
            try:
                login = datetime.datetime.strptime(" ".join(m.group(1).split()), "%a %b %d %H:%M:%S %Y").replace(tzinfo=datetime.timezone.utc).timestamp()
            except ValueError:
                login = None
            rest = m.group(2).strip()
        rows.append({"user": f[0], "tty": f[1], "from": f[2], "login": login, "status": rest[:60],
                     "source_class": ip_class(f[2]) if f[2] else "local"})
    return rows


def activity(prev_details):
    result = {"checked": time.time()}
    errors = {}
    for name, fn in (("sessions", live_sessions), ("accounts", lambda: sudo_privileges(accounts())),
                     ("last", last_records)):
        try:
            result[name] = fn()
        except Exception as e:
            errors[name] = f"{type(e).__name__}: {e}"[:200]
            result[name] = []
    try:
        result["timeline"], result["recent_logins"] = activity_timeline()
    except Exception as e:
        errors["timeline"] = f"{type(e).__name__}: {e}"[:200]
        result["timeline"], result["recent_logins"] = [], []

    # New users since the previous snapshot (persisted across collector runs in /run).
    names = sorted(a["user"] for a in result["accounts"])
    known = None
    try:
        with open(ACTIVITY_STATE, encoding="utf-8") as f:
            known = json.load(f).get("users")
    except (OSError, ValueError):
        known = None
    new_users = sorted(set(names) - set(known)) if known is not None else []
    if known is None or sorted(known) != names:
        try:
            with open(ACTIVITY_STATE, "w", encoding="utf-8") as f:
                json.dump({"users": names, "time": time.time()}, f)
        except OSError:
            pass
    result["new_users"] = new_users

    previous_activity = (((prev_details.get("details") or {}).get("data") or {}).get("activity") or {})
    logins = _AUTH_DATA.get("logins", [])
    for u in result["accounts"]:
        u["anchor"] = anchor_id("act-user", u["user"])
    password_logins = []
    if _AUTH_DATA.get("available"):
        attach_last_auth(result["accounts"], _AUTH_DATA["logins"])
        try:
            password_logins = complete_password_logins(logins, result["sessions"],
                                                       previous_activity.get("password_logins") or [])
        except Exception as e:
            errors["password_logins"] = f"{type(e).__name__}: {e}"[:200]
    elif "timeline" in errors:
        errors["password_logins"] = errors["timeline"]
        password_logins = previous_activity.get("password_logins") or []
    result["password_logins"] = password_logins[::-1]
    for l in logins:
        for k in ("_logout", "_closed", "_related"):
            l.pop(k, None)
    _AUTH_DATA.clear()

    flags = []
    for s in result["sessions"]:
        who = f"{s['user']} on {s['tty'] or 'no TTY'}"
        target = s.get("anchor") or "actsessions"
        if s["user"] == "root":
            flags.append({"level": "warning", "text": f"Root session open: {who}" + (f" since {int(s['started'])}" if s["started"] else ""), "started": s["started"], "target": target})
        if s["source_class"] == "public":
            flags.append({"level": "info", "text": f"Session from public IP {s['source']}: {who}", "target": target})
        if s["idle_seconds"] and s["idle_seconds"] >= IDLE_LONG_SECONDS:
            flags.append({"level": "info", "text": f"Session idle for {s['idle_seconds'] // 3600}h+: {who}", "target": target})
    for e in password_logins:
        flags.append({"level": "warning", "text": f"Password login: {e['user']} from {e['ip']} ({e.get('source_class') or ip_class(e['ip'])})",
                      "time": e["time"], "target": e.get("anchor") or "actpasswords"})
    for u in result["new_users"]:
        flags.append({"level": "warning", "text": f"New user since the previous snapshot: {u}", "target": anchor_id("act-user", u)})
    result["flags"] = flags
    if errors:
        result["errors"] = errors
    return result

def main():
    try:
        with open(OUT, encoding="utf-8") as f:
            prev = json.load(f)
    except (OSError, ValueError):
        prev = {}
    snap = {"collected": time.time()}
    now = time.time()
    collectors = {
        "ports": ports,
        "failed_units": failed_units,
        "docker": docker,
        "fail2ban": fail2ban,
        "updates": lambda: updates(prev),
        "tailscale": tailscale,
        "ssh": lambda: ssh_failures(prev),
    }
    for name, fn in collectors.items():
        try:
            data = fn()
            if name == "ssh":
                data, snap["_ssh"] = data
            snap[name] = {"data": data, "time": now}
        except Exception as e:
            old = prev.get(name, {})
            snap[name] = {"data": old.get("data"), "time": old.get("time"), "error": f"{type(e).__name__}: {e}"[:200]}
            if name == "ssh" and "_ssh" in prev:
                snap["_ssh"] = prev["_ssh"]
    snap["details"] = refresh_sessions(details(prev, (snap.get("updates") or {}).get("data")))
    if isinstance(snap["details"], dict) and isinstance(snap["details"].get("data"), dict):
        try:
            snap["details"]["data"]["fail2ban_jails"] = fail2ban_jails((snap.get("fail2ban") or {}).get("data"))
        except Exception as e:
            snap["details"]["data"]["fail2ban_jails"] = {"active": False, "jails": [], "error": f"{type(e).__name__}: {e}"[:200]}
    if isinstance(snap["details"], dict) and isinstance(snap["details"].get("data"), dict):
        snap["details"]["data"]["activity"] = activity(prev)
    snap["collected"] = time.time()
    fd, tmp = tempfile.mkstemp(prefix=".snapshot-", dir=OUT_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(snap, f, separators=(",", ":"))
        import grp
        os.chown(tmp, 0, grp.getgrnam("vps-dashboard").gr_gid)
        os.chmod(tmp, 0o640)
        os.replace(tmp, OUT)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


if __name__ == "__main__":
    main()
