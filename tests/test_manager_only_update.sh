#!/bin/bash
# A staged update may replace the manager and bot without restarting Telemt.
set -eo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir=$(mktemp -d)
export INSTALL_DIR="$test_dir/install"
export BACKUP_DIR="$INSTALL_DIR/backups"
mkdir -p "$INSTALL_DIR/mtproxy"
MTPROXYMAX_SOURCE_ONLY=true source "$repo/mtproxymax.sh"
trap 'rm -rf "$test_dir"' EXIT

check_root() { :; }
telegram_service_running() { [ "${bot_active:-true}" = true ]; }
telegram_restart_service() {
    printf 'restart\n' >> "$test_dir/restarts"
    if [ "${reject_new_bot:-false}" = true ]; then
        grep -q '^old daemon$' "$INSTALL_DIR/mtproxymax-telegram.sh"
    fi
}
docker() { printf 'unexpected docker invocation\n' >> "$test_dir/docker"; return 1; }

printf 'old manager\n' > "$INSTALL_DIR/mtproxymax"
printf 'old daemon\n' > "$INSTALL_DIR/mtproxymax-telegram.sh"
printf '[server]\nport = 443\n' > "$INSTALL_DIR/mtproxy/config.toml"
cp "$INSTALL_DIR/mtproxy/config.toml" "$test_dir/original-config"

cat > "$test_dir/candidate" <<'CANDIDATE'
GITHUB_REPO="SamNet-dev/MTProxyMax"
telegram_generate_service_script() {
    printf '%s\n' '#!/bin/sh' 'echo new daemon' > "$INSTALL_DIR/mtproxymax-telegram.sh"
}
CANDIDATE

reject_new_bot=true
if cli_main update --manager-only "$test_dir/candidate"; then
    echo 'Unexpected success after the bot rejected the upgrade' >&2
    exit 1
fi
grep -q '^old manager$' "$INSTALL_DIR/mtproxymax"
grep -q '^old daemon$' "$INSTALL_DIR/mtproxymax-telegram.sh"
[ "$(wc -l < "$test_dir/restarts")" -eq 2 ]
echo '  PASS  failed bot upgrade restores both files and starts the previous bot'

reject_new_bot=false
bot_active=false
cli_main update --manager-only "$test_dir/candidate"
cmp "$test_dir/candidate" "$INSTALL_DIR/mtproxymax"
grep -q '^echo new daemon$' "$INSTALL_DIR/mtproxymax-telegram.sh"
[ "$(wc -l < "$test_dir/restarts")" -eq 2 ]
cmp "$INSTALL_DIR/mtproxy/config.toml" "$test_dir/original-config"
[ ! -e "$test_dir/docker" ]
echo '  PASS  manager-only update preserves Telemt and the stopped bot state'
