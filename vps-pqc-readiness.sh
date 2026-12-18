#!/usr/bin/env bash
# Read-only PQC readiness and stage report.
#
# Measures the ssh and openssl binaries on PATH. Prints a human summary,
# or JSON with --json. Labels the host non-PQC, hybrid, or pure.
# Does not install packages, change SSH or TLS configuration, or read keys.
#
# Usage:
#   vps-pqc-readiness
#   vps-pqc-readiness --json
#
# Stage, from the measured binaries (a distro name never decides it):
#   non-PQC  classical, or sntrup761 without ML-KEM, or OpenSSL older than 3.5
#   hybrid   mlkem768x25519-sha256 and OpenSSL 3.5+ (TLS X25519MLKEM768)
#   pure     hybrid, plus exact ssh-mldsa44-ed25519, plus a FIPS 140-3
#            validated module. The experimental @openssh.com key name
#            does not count.

set -euo pipefail
LC_ALL=C
export LC_ALL

pqc_usage() {
    printf '%s\n' \
        "Usage: vps-pqc-readiness [--json]" \
        "Read-only report of ssh -V, ssh -Q kex, ssh -Q key, and openssl version." \
        "Labels the host non-PQC, hybrid, or pure. --json prints the same facts." \
        "Does not install packages, edit SSH or TLS configuration, or read keys."
}

pqc_json_escape() {
    local s=$1
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    s=${s//$'\n'/\\n}
    s=${s//$'\r'/\\r}
    s=${s//$'\t'/\\t}
    printf '%s' "$s"
}

pqc_bool() {
    if [[ "${1:-0}" == "1" ]]; then
        printf 'true'
    else
        printf 'false'
    fi
}

pqc_yesno() {
    if [[ "${1:-0}" == "1" ]]; then
        printf 'yes'
    else
        printf 'no'
    fi
}

pqc_trim() {
    local s=$1
    s=${s%$'\r'}
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

# 1 when an exact line is present. A longer name such as
# ssh-mldsa44-ed25519@openssh.com is not a match for ssh-mldsa44-ed25519.
# sntrup761 is the exception: OpenSSH 9.0–9.8 lists only
# sntrup761x25519-sha512@openssh.com, and 9.9+ adds the name without
# the suffix. Both exact lines count. The ML-DSA key name does not.
pqc_has_line() {
    local needle=$1 data=$2 line trimmed
    while IFS= read -r line; do
        trimmed="$(pqc_trim "$line")"
        [[ -z "$trimmed" ]] && continue
        [[ "$trimmed" == "$needle" ]] && return 0
    done <<< "$data"
    return 1
}

pqc_ge_35() {
    local ver=$1 major rest minor
    major=${ver%%.*}
    case "$major" in
        ''|*[!0-9]*) printf '0'; return ;;
    esac
    if (( major > 3 )); then
        printf '1'
        return
    fi
    if (( major < 3 )); then
        printf '0'
        return
    fi
    rest=${ver#*.}
    if [[ "$rest" == "$ver" ]]; then
        minor=0
    else
        minor=${rest%%.*}
    fi
    case "$minor" in
        ''|*[!0-9]*) minor=0 ;;
    esac
    if (( minor >= 5 )); then
        printf '1'
    else
        printf '0'
    fi
}

pqc_parse_openssl() {
    local raw=$1 impl ver
    pqc_ssl_impl="missing"
    pqc_ssl_ver=""
    pqc_ssl_ge_35=0
    [[ -n "$raw" ]] || return 0
    read -r impl ver _rest <<< "$raw"
    case "$impl" in
        OpenSSL)
            pqc_ssl_impl="OpenSSL"
            pqc_ssl_ver=$ver
            pqc_ssl_ge_35="$(pqc_ge_35 "$ver")"
            ;;
        LibreSSL)
            pqc_ssl_impl="LibreSSL"
            pqc_ssl_ver=$ver
            pqc_ssl_ge_35=0
            ;;
        *)
            pqc_ssl_impl="unknown"
            pqc_ssl_ver=""
            ;;
    esac
}

pqc_parse_ssh_version() {
    local raw=$1 rest i c out
    pqc_ssh_ver=""
    [[ "$raw" == *OpenSSH_* ]] || return 0
    rest=${raw#*OpenSSH_}
    out=""
    i=0
    while (( i < ${#rest} )); do
        c=${rest:i:1}
        case "$c" in
            [0-9]|.) out+=$c ;;
            *) break ;;
        esac
        i=$((i + 1))
    done
    pqc_ssh_ver=${out%.}
}

pqc_read_os() {
    local file=${PQC_OS_RELEASE:-/etc/os-release} line key val
    pqc_os_id=""
    pqc_os_version=""
    pqc_os_pretty=""
    if [[ -r "$file" ]]; then
        while IFS= read -r line; do
            line=${line%$'\r'}
            case "$line" in
                \#*|"") continue ;;
            esac
            key=${line%%=*}
            val=${line#*=}
            val=${val#\"}
            val=${val%\"}
            case "$key" in
                ID) pqc_os_id=$val ;;
                VERSION_ID) pqc_os_version=$val ;;
                PRETTY_NAME) pqc_os_pretty=$val ;;
            esac
        done < "$file"
    elif command -v sw_vers >/dev/null 2>&1; then
        pqc_os_id="macos"
        pqc_os_version="$(sw_vers -productVersion 2>/dev/null || true)"
        pqc_os_pretty="macOS ${pqc_os_version}"
    fi
}

pqc_kernel_fips() {
    local proc=${PQC_FIPS_PROC:-/proc/sys/crypto/fips_enabled} val
    pqc_kernel_fips=0
    if [[ -r "$proc" ]]; then
        val="$(tr -d '[:space:]' < "$proc" 2>/dev/null || true)"
        if [[ "$val" == "1" ]]; then
            pqc_kernel_fips=1
        fi
    fi
    return 0
}

# A FIPS provider is optional. Validated means the provider is active and
# the query text names a FIPS 140-3 validation (CMVP, certificate, or
# "validated"). Kernel FIPS mode alone is not that module.
pqc_parse_fips() {
    local providers=$1 extra=$2 line trimmed in_fips marker lower
    pqc_fips_provider=0
    pqc_fips_validated=0
    in_fips=0
    while IFS= read -r line; do
        trimmed="$(pqc_trim "$line")"
        case "$trimmed" in
            fips) in_fips=1 ;;
            "status: active")
                [[ "$in_fips" == "1" ]] && pqc_fips_provider=1
                ;;
            Providers:|Providers|"") ;;
            *:*) ;;
            *) in_fips=0 ;;
        esac
    done <<< "$providers"
    lower="$(printf '%s\n%s\n' "$providers" "$extra" | tr '[:upper:]' '[:lower:]')"
    marker=0
    if [[ "$lower" == *"cmvp"* ]]; then
        marker=1
    elif [[ "$lower" == *"fips 140-3"* && "$lower" == *"validat"* ]]; then
        marker=1
    elif [[ "$lower" == *"fips 140-3"* && "$lower" == *"certificate"* ]]; then
        marker=1
    fi
    if [[ "$pqc_fips_provider" == "1" && "$marker" == "1" ]]; then
        pqc_fips_validated=1
    fi
}

# Print another existing binary, or nothing. Never executes the file.
# A colon-separated override replaces the default candidate list.
pqc_extra_path() {
    local current=$1
    shift
    local candidate
    for candidate in "$@"; do
        [[ -n "$candidate" && -e "$candidate" ]] || continue
        [[ "$candidate" == "$current" ]] && continue
        printf '%s' "$candidate"
        return 0
    done
    printf ''
    return 0
}

pqc_from_override() {
    local current=$1 list=$2 piece rest
    rest=$list
    while [[ -n "$rest" ]]; do
        piece=${rest%%:*}
        if [[ "$rest" == *:* ]]; then
            rest=${rest#*:}
        else
            rest=""
        fi
        [[ -n "$piece" ]] || continue
        if [[ -e "$piece" && "$piece" != "$current" ]]; then
            printf '%s' "$piece"
            return 0
        fi
    done
    printf ''
    return 0
}

pqc_collect() {
    pqc_ssh_path=""
    pqc_ssh_raw=""
    pqc_kex=""
    pqc_keys=""
    pqc_ssl_path=""
    pqc_ssl_raw=""
    pqc_ssl_extra=""
    pqc_providers=""
    pqc_has_mlkem=0
    pqc_has_curve=0
    pqc_has_sntrup=0
    pqc_has_mldsa=0
    pqc_has_ed25519=0
    pqc_has_experimental=0
    pqc_hb_ssh=""
    pqc_hb_ssl=""

    pqc_ssh_path="$(command -v ssh 2>/dev/null || true)"
    if [[ ! -x "${pqc_ssh_path:-}" ]]; then
        pqc_ssh_path=""
    fi
    pqc_ssl_path="$(command -v openssl 2>/dev/null || true)"
    if [[ ! -x "${pqc_ssl_path:-}" ]]; then
        pqc_ssl_path=""
    fi

    if [[ -n "$pqc_ssh_path" ]]; then
        pqc_ssh_raw="$("$pqc_ssh_path" -V 2>&1 || true)"
        pqc_kex="$("$pqc_ssh_path" -Q kex 2>/dev/null || true)"
        pqc_keys="$("$pqc_ssh_path" -Q key 2>/dev/null || true)"
    fi
    if [[ -n "$pqc_ssl_path" ]]; then
        pqc_ssl_raw="$("$pqc_ssl_path" version 2>/dev/null || true)"
        pqc_ssl_extra="$("$pqc_ssl_path" version -a 2>/dev/null || true)"
        pqc_providers="$("$pqc_ssl_path" list -providers -verbose 2>/dev/null || true)"
    fi

    pqc_parse_ssh_version "$pqc_ssh_raw"
    pqc_parse_openssl "$pqc_ssl_raw"
    pqc_has_line "mlkem768x25519-sha256" "$pqc_kex" && pqc_has_mlkem=1 || true
    pqc_has_line "curve25519-sha256" "$pqc_kex" && pqc_has_curve=1 || true
    # OpenSSH 9.6 prints only the @openssh.com spelling. 9.9+ also prints
    # the name without that suffix. Either exact line is sntrup761.
    if pqc_has_line "sntrup761x25519-sha512" "$pqc_kex" \
        || pqc_has_line "sntrup761x25519-sha512@openssh.com" "$pqc_kex"; then
        pqc_has_sntrup=1
    fi
    pqc_has_line "ssh-mldsa44-ed25519" "$pqc_keys" && pqc_has_mldsa=1 || true
    pqc_has_line "ssh-ed25519" "$pqc_keys" && pqc_has_ed25519=1 || true
    pqc_has_line "ssh-mldsa44-ed25519@openssh.com" "$pqc_keys" && pqc_has_experimental=1 || true
    pqc_ssh_raw=${pqc_ssh_raw%%$'\n'*}
    pqc_ssl_raw=${pqc_ssl_raw%%$'\n'*}
    pqc_read_os
    pqc_kernel_fips
    pqc_parse_fips "$pqc_providers" "$pqc_ssl_extra"
    if [[ -n "${PQC_HOMEBREW_SSH_CANDIDATES+x}" ]]; then
        pqc_hb_ssh="$(pqc_from_override "$pqc_ssh_path" "$PQC_HOMEBREW_SSH_CANDIDATES")"
    else
        pqc_hb_ssh="$(pqc_extra_path "$pqc_ssh_path" \
            /opt/homebrew/bin/ssh \
            /opt/homebrew/opt/openssh/bin/ssh \
            /usr/local/opt/openssh/bin/ssh \
            /home/linuxbrew/.linuxbrew/bin/ssh \
            /home/linuxbrew/.linuxbrew/opt/openssh/bin/ssh)"
    fi
    if [[ -n "${PQC_HOMEBREW_OPENSSL_CANDIDATES+x}" ]]; then
        pqc_hb_ssl="$(pqc_from_override "$pqc_ssl_path" "$PQC_HOMEBREW_OPENSSL_CANDIDATES")"
    else
        pqc_hb_ssl="$(pqc_extra_path "$pqc_ssl_path" \
            /opt/homebrew/bin/openssl \
            /opt/homebrew/opt/openssl@3/bin/openssl \
            /usr/local/opt/openssl@3/bin/openssl \
            /home/linuxbrew/.linuxbrew/bin/openssl \
            /home/linuxbrew/.linuxbrew/opt/openssl@3/bin/openssl)"
    fi
}

pqc_ssh_label() {
    if [[ -n "${pqc_ssh_ver:-}" ]]; then
        printf 'OpenSSH %s' "$pqc_ssh_ver"
    else
        printf 'OpenSSH unknown'
    fi
}

pqc_ssl_label() {
    if [[ -n "${pqc_ssl_ver:-}" && "${pqc_ssl_impl:-missing}" != "missing" ]]; then
        printf '%s %s' "$pqc_ssl_impl" "$pqc_ssl_ver"
    elif [[ "${pqc_ssl_impl:-missing}" == "missing" ]]; then
        printf 'openssl missing'
    else
        printf '%s' "$pqc_ssl_impl"
    fi
}

pqc_decide() {
    local ssh_l ssl_l curve_note experimental_note fips_note debian_note ubuntu_note arch_note
    pqc_stage="non-PQC"
    pqc_gap=""
    ssh_l="$(pqc_ssh_label)"
    ssl_l="$(pqc_ssl_label)"
    curve_note=""
    experimental_note=""
    fips_note=""
    debian_note=""
    ubuntu_note=""
    arch_note=""

    if [[ "$pqc_has_curve" == "1" ]]; then
        curve_note=" curve25519-sha256 is listed and stays as a fallback."
    else
        curve_note=" curve25519-sha256 is not listed; the hybrid stage keeps it so older clients can connect."
    fi
    if [[ "$pqc_has_experimental" == "1" && "$pqc_has_mldsa" != "1" ]]; then
        experimental_note=" ssh -Q key lists the experimental ssh-mldsa44-ed25519@openssh.com name, which is not ssh-mldsa44-ed25519."
    fi
    if [[ "$pqc_fips_provider" == "1" && "$pqc_fips_validated" != "1" ]]; then
        fips_note=" A FIPS provider is active, and it is not a FIPS 140-3 validated module."
    fi
    if [[ "${pqc_os_id:-}" == "debian" && "${pqc_os_version:-}" == 13* && "$pqc_has_mldsa" != "1" ]]; then
        debian_note=" On Debian 13, ssh-mldsa44-ed25519 needs OpenSSH 10.6 from trixie-backports."
    fi
    if [[ "${pqc_os_id:-}" == "ubuntu" && "${pqc_os_version:-}" == 24.04* && "$pqc_has_sntrup" == "1" && "$pqc_has_mlkem" != "1" && "$pqc_ssl_ge_35" != "1" ]]; then
        ubuntu_note=" Ubuntu 24.04 ${ssh_l} sntrup761 + ${ssl_l} -> non-PQC for ML-KEM until ssh -Q kex lists mlkem768x25519-sha256 and openssl version is 3.5 or newer."
    fi
    if [[ "${pqc_os_id:-}" == "arch" ]]; then
        arch_note=" Arch is rolling; this stage is from ssh -V and openssl version, not from the distro name."
    fi

    if [[ "$pqc_has_mlkem" == "1" && "$pqc_ssl_ge_35" == "1" && "$pqc_has_mldsa" == "1" && "$pqc_fips_validated" == "1" ]]; then
        pqc_stage="pure"
        pqc_gap="pure: ssh -Q key lists ssh-mldsa44-ed25519, ${ssl_l} is 3.5 or newer so TLS X25519MLKEM768 probes can run, and a FIPS 140-3 validated module is present. mlkem768x25519-sha256 is listed.${curve_note} Ed25519 can stay beside ssh-mldsa44-ed25519 until both ends list that key. The experimental ssh-mldsa44-ed25519@openssh.com name is not used.${arch_note}"
        return 0
    fi

    if [[ "$pqc_has_mlkem" == "1" && "$pqc_ssl_ge_35" == "1" ]]; then
        pqc_stage="hybrid"
        if [[ "$pqc_has_mldsa" == "1" ]]; then
            pqc_gap="hybrid: ssh -Q kex lists mlkem768x25519-sha256 and ${ssl_l} can run TLS X25519MLKEM768 probes.${curve_note} ssh -Q key lists ssh-mldsa44-ed25519, and pure still needs a NIST CMVP FIPS 140-3 validated module.${fips_note}${experimental_note}${arch_note}"
        else
            pqc_gap="hybrid: ssh -Q kex lists mlkem768x25519-sha256 and ${ssl_l} can run TLS X25519MLKEM768 probes.${curve_note} Ed25519 login and host keys stay until ssh -Q key lists ssh-mldsa44-ed25519 (OpenSSH 10.6). The experimental ssh-mldsa44-ed25519@openssh.com name is not that key.${experimental_note}${debian_note}${fips_note}${arch_note}"
        fi
        return 0
    fi

    pqc_stage="non-PQC"
    if [[ -z "$pqc_ssh_path" && -z "$pqc_ssl_path" ]]; then
        pqc_gap="non-PQC: ssh and openssl were not found on PATH, so mlkem768x25519-sha256 and TLS X25519MLKEM768 were not measured.${arch_note}"
    elif [[ -z "$pqc_ssh_path" ]]; then
        pqc_gap="non-PQC: ssh was not found on PATH, so mlkem768x25519-sha256 was not measured.${arch_note}"
    elif [[ "$pqc_ssl_impl" == "LibreSSL" ]]; then
        pqc_gap="non-PQC: the openssl binary on PATH is ${ssl_l}, not OpenSSL 3.5 or newer, so TLS X25519MLKEM768 probes cannot run. Score the binary on PATH. A Homebrew openssl@3 stays off the system loader and does not change this stage unless it is the openssl on PATH."
        if [[ "$pqc_has_mlkem" != "1" ]]; then
            pqc_gap="${pqc_gap} ${ssh_l} does not list mlkem768x25519-sha256."
        fi
        pqc_gap="${pqc_gap}${arch_note}"
    elif [[ "$pqc_ssl_impl" == "missing" ]]; then
        pqc_gap="non-PQC: openssl was not found on PATH, so TLS X25519MLKEM768 probes cannot run."
        if [[ "$pqc_has_mlkem" != "1" ]]; then
            pqc_gap="${pqc_gap} ${ssh_l} does not list mlkem768x25519-sha256."
        fi
        pqc_gap="${pqc_gap}${arch_note}"
    elif [[ "$pqc_has_mlkem" == "1" && "$pqc_ssl_ge_35" != "1" ]]; then
        pqc_gap="non-PQC: ssh -Q kex lists mlkem768x25519-sha256, but ${ssl_l} is older than 3.5, so TLS X25519MLKEM768 probes cannot run. Hybrid needs both. Skip TLS probes until openssl version is 3.5 or newer.${arch_note}"
    elif [[ "$pqc_has_mlkem" != "1" && "$pqc_ssl_ge_35" == "1" ]]; then
        pqc_gap="non-PQC: ${ssl_l} is 3.5 or newer, but ssh -Q kex does not list mlkem768x25519-sha256. Hybrid needs that SSH key exchange.${arch_note}"
    elif [[ "$pqc_has_sntrup" == "1" ]]; then
        pqc_gap="non-PQC for ML-KEM: ${ssh_l} lists sntrup761 (sntrup761x25519-sha512 or sntrup761x25519-sha512@openssh.com) and does not list mlkem768x25519-sha256. ${ssl_l} is older than 3.5, so TLS X25519MLKEM768 probes cannot run. Hybrid needs mlkem768x25519-sha256 and OpenSSL 3.5 or newer. Skip TLS probes until openssl version is 3.5 or newer.${ubuntu_note}${arch_note}"
    else
        pqc_gap="non-PQC: ${ssh_l} does not list mlkem768x25519-sha256, and ${ssl_l} is older than 3.5, so TLS X25519MLKEM768 probes cannot run. Skip TLS probes until OpenSSL is 3.5 or newer. Plan a release upgrade with a snapshot.${arch_note}"
    fi
}

pqc_windows_note() {
    pqc_windows_note_text=""
    case "$(uname -s 2>/dev/null || true)" in
        MINGW*|MSYS*|CYGWIN*|Windows*)
            pqc_windows_note_text="Win32-OpenSSH: measure ssh -V, ssh -Q kex, and ssh -Q key in PowerShell. The standard hybrid key type was not in the newest build at the time of writing (10.4 Preview). Watch https://github.com/PowerShell/Win32-OpenSSH/releases. Schannel hybrid TLS is a separate Microsoft note."
            ;;
    esac
    if [[ "${pqc_os_id:-}" == "windows" && -z "$pqc_windows_note_text" ]]; then
        pqc_windows_note_text="Win32-OpenSSH: measure ssh -V, ssh -Q kex, and ssh -Q key in PowerShell. The standard hybrid key type was not in the newest build at the time of writing (10.4 Preview). Watch https://github.com/PowerShell/Win32-OpenSSH/releases. Schannel hybrid TLS is a separate Microsoft note."
    fi
}

pqc_print_human() {
    local tls hb
    if [[ "$pqc_ssl_ge_35" == "1" ]]; then
        tls="ready"
    else
        tls="not-ready"
    fi
    printf '%s\n' "stage: ${pqc_stage}"
    printf '%s\n' "gap: ${pqc_gap}"
    if [[ -n "${pqc_os_id:-}" ]]; then
        printf '%s\n' "os: ${pqc_os_id} ${pqc_os_version}"
    fi
    printf '%s\n' "ssh: ${pqc_ssh_path:-missing}"
    printf '%s\n' "ssh -V: ${pqc_ssh_raw:-missing}"
    printf '%s\n' "kex mlkem768x25519-sha256: $(pqc_yesno "$pqc_has_mlkem")"
    printf '%s\n' "kex curve25519-sha256: $(pqc_yesno "$pqc_has_curve")"
    printf '%s\n' "kex sntrup761x25519-sha512: $(pqc_yesno "$pqc_has_sntrup")"
    printf '%s\n' "key ssh-mldsa44-ed25519: $(pqc_yesno "$pqc_has_mldsa")"
    printf '%s\n' "key ssh-ed25519: $(pqc_yesno "$pqc_has_ed25519")"
    printf '%s\n' "key ssh-mldsa44-ed25519@openssh.com: $(pqc_yesno "$pqc_has_experimental")"
    printf '%s\n' "openssl: ${pqc_ssl_path:-missing}"
    printf '%s\n' "openssl version: ${pqc_ssl_raw:-missing}"
    printf '%s\n' "tls X25519MLKEM768: ${tls}"
    printf '%s\n' "fips provider: $(pqc_yesno "$pqc_fips_provider")"
    printf '%s\n' "fips validated: $(pqc_yesno "$pqc_fips_validated")"
    printf '%s\n' "kernel fips: $(pqc_yesno "$pqc_kernel_fips")"
    if [[ -n "${pqc_hb_ssh:-}" ]]; then
        hb="homebrew ssh: ${pqc_hb_ssh} (not used; system loader unchanged)"
        printf '%s\n' "$hb"
    fi
    if [[ -n "${pqc_hb_ssl:-}" ]]; then
        hb="homebrew openssl: ${pqc_hb_ssl} (not used; system loader unchanged)"
        printf '%s\n' "$hb"
    fi
    if [[ -n "${pqc_windows_note_text:-}" ]]; then
        printf '%s\n' "windows: ${pqc_windows_note_text}"
    fi
}

pqc_print_json() {
    local tls_ready
    tls_ready=$pqc_ssl_ge_35
    printf '{\n'
    printf '  "tool": "vps-pqc-readiness",\n'
    printf '  "read_only": true,\n'
    printf '  "stage": "%s",\n' "$(pqc_json_escape "$pqc_stage")"
    printf '  "gap": "%s",\n' "$(pqc_json_escape "$pqc_gap")"
    printf '  "os": {"id": "%s", "version_id": "%s", "pretty_name": "%s"},\n' \
        "$(pqc_json_escape "${pqc_os_id:-}")" \
        "$(pqc_json_escape "${pqc_os_version:-}")" \
        "$(pqc_json_escape "${pqc_os_pretty:-}")"
    printf '  "ssh": {\n'
    printf '    "path": "%s",\n' "$(pqc_json_escape "${pqc_ssh_path:-}")"
    printf '    "version_raw": "%s",\n' "$(pqc_json_escape "${pqc_ssh_raw:-}")"
    printf '    "version": "%s",\n' "$(pqc_json_escape "${pqc_ssh_ver:-}")"
    printf '    "kex": {"mlkem768x25519-sha256": %s, "curve25519-sha256": %s, "sntrup761x25519-sha512": %s},\n' \
        "$(pqc_bool "$pqc_has_mlkem")" "$(pqc_bool "$pqc_has_curve")" "$(pqc_bool "$pqc_has_sntrup")"
    printf '    "key": {"ssh-mldsa44-ed25519": %s, "ssh-ed25519": %s, "ssh-mldsa44-ed25519@openssh.com": %s}\n' \
        "$(pqc_bool "$pqc_has_mldsa")" "$(pqc_bool "$pqc_has_ed25519")" "$(pqc_bool "$pqc_has_experimental")"
    printf '  },\n'
    printf '  "openssl": {\n'
    printf '    "path": "%s",\n' "$(pqc_json_escape "${pqc_ssl_path:-}")"
    printf '    "version_raw": "%s",\n' "$(pqc_json_escape "${pqc_ssl_raw:-}")"
    printf '    "implementation": "%s",\n' "$(pqc_json_escape "${pqc_ssl_impl:-missing}")"
    printf '    "version": "%s",\n' "$(pqc_json_escape "${pqc_ssl_ver:-}")"
    printf '    "at_least_3_5": %s,\n' "$(pqc_bool "$pqc_ssl_ge_35")"
    printf '    "tls_group": "X25519MLKEM768",\n'
    printf '    "tls_probe_ready": %s\n' "$(pqc_bool "$tls_ready")"
    printf '  },\n'
    printf '  "fips": {"provider_active": %s, "validated": %s, "kernel_fips": %s},\n' \
        "$(pqc_bool "$pqc_fips_provider")" "$(pqc_bool "$pqc_fips_validated")" "$(pqc_bool "$pqc_kernel_fips")"
    printf '  "homebrew": {"ssh_path": "%s", "openssl_path": "%s"},\n' \
        "$(pqc_json_escape "${pqc_hb_ssh:-}")" "$(pqc_json_escape "${pqc_hb_ssl:-}")"
    printf '  "windows_note": "%s"\n' "$(pqc_json_escape "${pqc_windows_note_text:-}")"
    printf '}\n'
}

pqc_main() {
    local json=0 arg
    for arg in "$@"; do
        case "$arg" in
            --json) json=1 ;;
            --help|-h) pqc_usage; return 0 ;;
            *) pqc_usage >&2; return 2 ;;
        esac
    done
    pqc_collect
    pqc_decide
    pqc_windows_note
    if [[ "$json" == "1" ]]; then
        pqc_print_json
    else
        pqc_print_human
    fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    pqc_main "$@"
fi
