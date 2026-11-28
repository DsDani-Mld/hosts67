#!/usr/bin/env bash
#
# lab5.sh - verify that the names in /etc/hosts resolve to the same address
#           in DNS.
#
# Usage:
#   ./lab5.sh [dns-server] [hosts-file]
#
# Defaults:
#   dns-server   8.8.8.8
#   hosts-file   /etc/hosts
#
# Every non-comment entry is looked up on the given DNS server. Loopback
# entries (127.0.0.0/8, ::1, 0.0.0.0) are skipped, since they are local by
# definition and are never expected to match public DNS.
#
# Exit status:
#   0  every checked entry matched
#   1  at least one entry is bogus
#   2  usage or environment error

set -u

readonly DEFAULT_DNS="8.8.8.8"

usage() {
    cat <<'EOF'
Usage: ./lab5.sh [dns-server] [hosts-file]

Check that every name in a hosts file resolves to the same address in DNS.

Arguments:
  dns-server   DNS server to query      (default: 8.8.8.8)
  hosts-file   hosts file to check      (default: /etc/hosts)

Exit status:
  0  every checked entry matched
  1  at least one entry is bogus
  2  usage or environment error
EOF
}

case "${1:-}" in
    -h|--help)
        usage
        exit 0
        ;;
esac

DNS_SERVER="${1:-$DEFAULT_DNS}"
HOSTS_FILE="${2:-/etc/hosts}"

if [[ ! -r "$HOSTS_FILE" ]]; then
    echo "Error: cannot read hosts file: $HOSTS_FILE" >&2
    exit 2
fi

if ! command -v dig >/dev/null 2>&1 && ! command -v nslookup >/dev/null 2>&1; then
    echo "Error: neither dig nor nslookup is installed" >&2
    exit 2
fi

# resolve <name> <A|AAAA>
# Print every address the DNS server returns for the name. Returns no output
# when the name does not resolve.
resolve() {
    local name="$1"
    local type="$2"

    if command -v dig >/dev/null 2>&1; then
        dig +short +time=3 +tries=1 -type="$type" "@$DNS_SERVER" "$name" 2>/dev/null \
            | grep -E '^[0-9a-fA-F:.]+$'
        return
    fi

    # nslookup fallback: keep the Address: lines that follow the Name: line,
    # so the resolver's own address is never mistaken for an answer.
    nslookup -type="$type" "$name" "$DNS_SERVER" 2>/dev/null \
        | awk '
            /^Name:/                  { found = 1; next }
            found && /^Address(es)?:/ { print $2 }
        '
}

checked=0
bogus=0

while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"                 # drop comments
    read -r -a fields <<< "$line"      # split on whitespace

    (( ${#fields[@]} >= 2 )) || continue

    ip="${fields[0]}"

    case "$ip" in
        127.*|::1|0.0.0.0) continue ;;  # loopback / unspecified
    esac

    type=A
    [[ "$ip" == *:* ]] && type=AAAA

    for name in "${fields[@]:1}"; do
        checked=$((checked + 1))
        resolved="$(resolve "$name" "$type")"

        if [[ -n "$resolved" ]] && grep -qxF -- "$ip" <<< "$resolved"; then
            printf 'Valid IP for %s (%s)\n' "$name" "$ip"
        else
            printf 'Bogus IP for %s in /etc/hosts!\n' "$name"
            bogus=$((bogus + 1))
        fi
    done
done < "$HOSTS_FILE"

printf 'Checked %d entries, %d bogus.\n' "$checked" "$bogus" >&2
echo "studentA: VM tudorbichis2"

(( bogus == 0 ))
