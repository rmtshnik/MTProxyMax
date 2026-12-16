#!/bin/bash
set -euo pipefail

test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT

# Read the daemon's functions, rather than the manager's get_cached_ip.
awk '/^_TG_IP_CACHE=/,/^# Minimal Telegram send/' \
    "$(dirname "${BASH_SOURCE[0]}")/../mtproxymax.sh" > "$test_dir/ip-cache.sh"
source "$test_dir/ip-cache.sh"

lookup_ip=203.0.113.9
lookup_status=0
curl() {
    printf 'lookup\n' >> "$test_dir/lookups"
    printf '%s\n' "$lookup_ip"
    return "$lookup_status"
}

check_cache() {
    local expected_ip="$1" expected_lookups="$2" actual_ip actual_lookups
    actual_ip=$(get_cached_ip)
    actual_lookups=$(wc -l < "$test_dir/lookups")
    if [ "$actual_ip" != "$expected_ip" ] || [ "$actual_lookups" -ne "$expected_lookups" ]; then
        printf 'FAIL: expected IP %q and %s lookups, got %q and %s\n' \
            "$expected_ip" "$expected_lookups" "$actual_ip" "$actual_lookups" >&2
        exit 1
    fi
}

: > "$test_dir/lookups"
CUSTOM_IP=203.0.113.10
_tg_refresh_ip_cache 1000
check_cache "$CUSTOM_IP" 0

CUSTOM_IP=
lookup_status=22
_tg_refresh_ip_cache 1000
check_cache "" 1
_tg_refresh_ip_cache 1299
check_cache "" 1

lookup_status=0
_tg_refresh_ip_cache 1300
check_cache "$lookup_ip" 2
_tg_refresh_ip_cache 1599
check_cache "$lookup_ip" 2

lookup_status=22
_tg_refresh_ip_cache 1600
check_cache "$lookup_ip" 3
_tg_refresh_ip_cache 1899
check_cache "$lookup_ip" 3

lookup_ip=203.0.113.11
lookup_status=0
_tg_refresh_ip_cache 1900
check_cache "$lookup_ip" 4
echo "PASS: Telegram IP cache survives repeated reads and failed refreshes"
