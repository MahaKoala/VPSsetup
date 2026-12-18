---
name: vps-verify
description: Run VerifyChecklist and explain the result without changing SSH or the firewall.
---

# VPS verify

Run `sudo /usr/local/sbin/VerifyChecklist.sh`. Report ok, warn, and fail lines. The install `[STATUS]` tally is the latest run (`--report`); `--list-runs` lists saved runs and `--log <file>` reads a specific one. Do not change SSH, UFW, or fail2ban while reading the report.
