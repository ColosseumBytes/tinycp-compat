#!/bin/bash
#
# ColosseumBytes - TinyCP Compatibility Layer Installer
# Version 1.0.1
#

set -u
set -o pipefail

VERSION="1.0.1"

EXPECTED_TINYCP="2.321.0"
EXPECTED_APACHE="2.4.41-4ubuntu3.23+esm6"

BASE="$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd
)"

OFFICIAL_LIB="/usr/local/lib/colosseumbytes/tinycp-compat"
STATE="/var/lib/colosseumbytes/tinycp-compat"

DROPIN_DIR="/etc/systemd/system/tinycp.service.d"
OFFICIAL_DROPIN="$DROPIN_DIR/colosseumbytes-compat.conf"
LEGACY_DROPIN="$DROPIN_DIR/apachectl-compat.conf"

BACKUP_ROOT="/root/colosseumbytes-tinycp-compat-backups"
STAMP="$(date +%Y%m%d_%H%M%S)"
BACKUP="$BACKUP_ROOT/$STAMP"

rollback_install()
{
    echo
    echo "!!! INSTALLATION FAILED - ROLLING BACK !!!"

    echo
    echo "Restoring previous ColosseumBytes files..."

    if [[ -d "$BACKUP/official-lib" ]]; then
        rm -rf "$OFFICIAL_LIB"
        install -d -m 0755 "$(dirname "$OFFICIAL_LIB")"
        cp -a "$BACKUP/official-lib" "$OFFICIAL_LIB"
    else
        rm -rf "$OFFICIAL_LIB"
    fi

    for name in \
        colosseumbytes-tinycp-ghost-cleanup \
        colosseumbytes-tinycp-health \
        colosseumbytes-tinycp-rollback
    do
        if [[ -f "$BACKUP/$name" ]]; then
            cp -a "$BACKUP/$name" "/usr/local/sbin/$name"
        else
            rm -f "/usr/local/sbin/$name"
        fi
    done

    echo
    echo "Restoring previous TinyCP systemd integration..."

    rm -f "$OFFICIAL_DROPIN"
    rm -f "$LEGACY_DROPIN"

    if [[ -f "$BACKUP/colosseumbytes-compat.conf" ]]; then
        cp -a \
            "$BACKUP/colosseumbytes-compat.conf" \
            "$OFFICIAL_DROPIN"
    elif [[ -f "$BACKUP/apachectl-compat.conf" ]]; then
        cp -a \
            "$BACKUP/apachectl-compat.conf" \
            "$LEGACY_DROPIN"
    fi

    systemctl daemon-reload

    if ! systemctl restart tinycp; then
        echo "ERROR: TinyCP restart failed during rollback."
        return 1
    fi

    sleep 2

    if systemctl is-active --quiet tinycp; then
        echo "TinyCP rollback state: active"
    else
        echo "ERROR: TinyCP is not active after rollback."
        return 1
    fi

    if /usr/sbin/apache2ctl configtest >/dev/null 2>&1; then
        echo "Apache rollback state: Syntax OK"
    else
        echo "ERROR: Apache configtest failed after rollback."
        return 1
    fi

    echo
    echo "Previous ColosseumBytes compatibility state restored."
    echo "Backup: $BACKUP"
}

trap 'echo "Installer interrupted."; exit 130' INT TERM

if [[ "$(id -u)" -ne 0 ]]; then
    echo "ERROR: installer must run as root"
    exit 77
fi

echo '============================================================'
echo " ColosseumBytes TinyCP Compatibility Layer v$VERSION"
echo ' Installer'
echo '============================================================'
echo

echo '=== PREFLIGHT ==='

TINYCP_VERSION="$(
    dpkg-query -W -f='${Version}' tinycp 2>/dev/null || true
)"

APACHE_VERSION="$(
    dpkg-query -W -f='${Version}' apache2-bin 2>/dev/null || true
)"

echo "TinyCP      : $TINYCP_VERSION"
echo "apache2-bin : $APACHE_VERSION"

if [[ "$TINYCP_VERSION" != "$EXPECTED_TINYCP" ]]; then
    echo "ERROR: TinyCP version is not validated."
    exit 1
fi

if [[ "$APACHE_VERSION" != "$EXPECTED_APACHE" ]]; then
    echo "ERROR: Apache version is not validated."
    exit 1
fi

for f in \
    "$BASE/lib/apachectl" \
    "$BASE/lib/tar" \
    "$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup" \
    "$BASE/sbin/colosseumbytes-tinycp-health" \
    "$BASE/sbin/colosseumbytes-tinycp-rollback"
do
    if [[ ! -f "$f" ]]; then
        echo "ERROR: missing build component: $f"
        exit 1
    fi

    if ! bash -n "$f"; then
        echo "ERROR: Bash syntax failure: $f"
        exit 1
    fi
done

if ! /usr/sbin/apache2ctl configtest >/dev/null 2>&1; then
    echo "ERROR: Apache configtest failed before installation."
    exit 1
fi

REAL_APACHE_MODULES="$(
    /usr/sbin/apachectl -M 2>&1
)"
REAL_APACHE_RC=$?

if (( REAL_APACHE_RC != 0 )); then
    echo "ERROR: unable to inspect real Apache modules."
    printf '%s\n' "$REAL_APACHE_MODULES"
    exit 1
fi

if grep -qE \
    '^[[:space:]]*proxy_http2_module[[:space:]]' \
    <<<"$REAL_APACHE_MODULES"
then
    echo "ERROR: real Apache unexpectedly loads proxy_http2_module."
    exit 1
fi

DIVERSION_EXPECTED='local diversion of /etc/apache2/mods-available/proxy_http2.load to /etc/apache2/mods-available/proxy_http2.load.distrib'

DIVERSION_STATE="$(
    dpkg-divert --list \
        '/etc/apache2/mods-available/proxy_http2.load' \
        2>/dev/null
)"
DIVERSION_RC=$?

if (( DIVERSION_RC != 0 )); then
    echo "ERROR: unable to inspect proxy_http2 dpkg-divert state."
    exit 1
fi

if [[ "$DIVERSION_STATE" != "$DIVERSION_EXPECTED" ]]; then
    echo "ERROR: expected proxy_http2 diversion is missing or unexpected."
    echo "Actual: $DIVERSION_STATE"
    exit 1
fi

if ! grep -qF \
    '# proxy_http2 intentionally disabled.' \
    /etc/apache2/mods-available/proxy_http2.load 2>/dev/null
then
    echo "ERROR: expected proxy_http2 placeholder is missing."
    exit 1
fi

if ! systemctl is-active --quiet tinycp; then
    echo "ERROR: TinyCP is not active before installation."
    exit 1
fi

if ! systemctl is-active --quiet apache2; then
    echo "ERROR: Apache is not active before installation."
    exit 1
fi

echo "Preflight: OK"

echo
echo '=== BACKUP ==='

install -d -m 0700 "$BACKUP"
install -d -m 0755 "$STATE"

if [[ -d "$OFFICIAL_LIB" ]]; then
    cp -a "$OFFICIAL_LIB" "$BACKUP/official-lib"
fi

if [[ -f "$OFFICIAL_DROPIN" ]]; then
    cp -a \
        "$OFFICIAL_DROPIN" \
        "$BACKUP/colosseumbytes-compat.conf"
fi

if [[ -f "$LEGACY_DROPIN" ]]; then
    cp -a \
        "$LEGACY_DROPIN" \
        "$BACKUP/apachectl-compat.conf"
fi

for f in \
    /usr/local/sbin/colosseumbytes-tinycp-ghost-cleanup \
    /usr/local/sbin/colosseumbytes-tinycp-health \
    /usr/local/sbin/colosseumbytes-tinycp-rollback
do
    if [[ -f "$f" ]]; then
        cp -a "$f" "$BACKUP/"
    fi
done

printf '%s\n' "$BACKUP" > "$STATE/last-backup"

echo "Backup: $BACKUP"

echo
echo '=== INSTALL FILES ==='

install -d -m 0755 \
    /usr/local/lib/colosseumbytes \
    "$OFFICIAL_LIB"

install -m 0755 \
    "$BASE/lib/apachectl" \
    "$OFFICIAL_LIB/apachectl"

install -m 0755 \
    "$BASE/lib/tar" \
    "$OFFICIAL_LIB/tar"

install -m 0644 \
    "$BASE/VERSION" \
    "$OFFICIAL_LIB/VERSION"

install -m 0644 \
    "$BASE/README.md" \
    "$OFFICIAL_LIB/README.md"

install -m 0755 \
    "$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup" \
    /usr/local/sbin/colosseumbytes-tinycp-ghost-cleanup

install -m 0755 \
    "$BASE/sbin/colosseumbytes-tinycp-health" \
    /usr/local/sbin/colosseumbytes-tinycp-health

install -m 0755 \
    "$BASE/sbin/colosseumbytes-tinycp-rollback" \
    /usr/local/sbin/colosseumbytes-tinycp-rollback

echo "Files installed."

echo
echo '=== SYSTEMD INTEGRATION ==='

install -d -m 0755 "$DROPIN_DIR"

cat > "$OFFICIAL_DROPIN" <<DROPIN
[Service]
Environment="PATH=$OFFICIAL_LIB:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
DROPIN

# The official drop-in replaces the laboratory version.
rm -f "$LEGACY_DROPIN"

systemctl daemon-reload

echo "Official TinyCP PATH configured."

echo
echo '=== ACTIVATE ==='

if ! systemctl restart tinycp; then
    rollback_install
    exit 1
fi

sleep 3

if ! systemctl is-active --quiet tinycp; then
    rollback_install
    exit 1
fi

PID="$(
    systemctl show tinycp \
        -p MainPID \
        --value
)"

if [[ ! -r "/proc/$PID/environ" ]]; then
    rollback_install
    exit 1
fi

PROCESS_PATH="$(
    tr '\0' '\n' <"/proc/$PID/environ" |
    sed -n 's/^PATH=//p'
)"

case ":$PROCESS_PATH:" in
    *":$OFFICIAL_LIB:"*)
        ;;
    *)
        echo "ERROR: TinyCP did not receive official PATH."
        rollback_install
        exit 1
        ;;
esac

echo "TinyCP is using official ColosseumBytes PATH."

echo
echo '=== HEALTH CHECK ==='

if ! /usr/local/sbin/colosseumbytes-tinycp-health; then
    rollback_install
    exit 1
fi

cat > "$STATE/install.info" <<INFO
version=$VERSION
installed_at=$(date --iso-8601=seconds)
backup=$BACKUP
tinycp_version=$TINYCP_VERSION
apache_version=$APACHE_VERSION
INFO

echo
echo '============================================================'
echo ' INSTALLATION COMPLETED SUCCESSFULLY'
echo '============================================================'
echo
echo "ColosseumBytes TinyCP Compatibility Layer v$VERSION"
echo "Backup: $BACKUP"
