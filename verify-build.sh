#!/bin/bash

set -u

BASE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

echo '============================================================'
echo ' ColosseumBytes TinyCP Compatibility Layer - Build Verify'
echo '============================================================'
echo

ERRORS=0

check()
{
    if "$@"; then
        echo "OK   $*"
    else
        echo "FAIL $*"
        ERRORS=$((ERRORS + 1))
    fi
}

echo '=== FILES ==='

for f in \
    "$BASE/lib/apachectl" \
    "$BASE/lib/tar" \
    "$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup" \
    "$BASE/sbin/colosseumbytes-tinycp-health" \
    "$BASE/sbin/colosseumbytes-tinycp-rollback" \
    "$BASE/install.sh" \
    "$BASE/VERSION" \
    "$BASE/README.md"
do
    if [[ -f "$f" ]]; then
        echo "OK   $f"
    else
        echo "FAIL $f"
        ERRORS=$((ERRORS + 1))
    fi
done

echo
echo '=== BASH SYNTAX ==='

for f in \
    "$BASE/lib/apachectl" \
    "$BASE/lib/tar" \
    "$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup" \
    "$BASE/sbin/colosseumbytes-tinycp-health" \
    "$BASE/sbin/colosseumbytes-tinycp-rollback" \
    "$BASE/install.sh"
do
    if bash -n "$f"; then
        echo "OK   $(basename "$f")"
    else
        echo "FAIL $(basename "$f")"
        ERRORS=$((ERRORS + 1))
    fi
done

echo
echo '=== BRANDING ==='

for f in \
    "$BASE/lib/apachectl" \
    "$BASE/lib/tar" \
    "$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup"
do
    if grep -qF 'ColosseumBytes' "$f"; then
        echo "OK   $(basename "$f")"
    else
        echo "FAIL $(basename "$f") missing ColosseumBytes identification"
        ERRORS=$((ERRORS + 1))
    fi
done

echo
echo '=== VALIDATED ENVIRONMENT ==='

TINYCP_VERSION="$(dpkg-query -W -f='${Version}' tinycp 2>/dev/null || true)"
APACHE_VERSION="$(dpkg-query -W -f='${Version}' apache2-bin 2>/dev/null || true)"

echo "TinyCP      : $TINYCP_VERSION"
echo "apache2-bin : $APACHE_VERSION"

if [[ "$TINYCP_VERSION" == "2.321.0" ]]; then
    echo "OK   TinyCP validated version"
else
    echo "FAIL TinyCP version differs from 2.321.0"
    ERRORS=$((ERRORS + 1))
fi

if [[ "$APACHE_VERSION" == "2.4.41-4ubuntu3.23+esm6" ]]; then
    echo "OK   Apache validated ESM version"
else
    echo "FAIL Apache version differs from validated ESM build"
    ERRORS=$((ERRORS + 1))
fi

echo
echo '=== REAL APACHE ==='

if /usr/sbin/apache2ctl configtest >/dev/null 2>&1; then
    echo "OK   Apache Syntax OK"
else
    echo "FAIL Apache configtest"
    ERRORS=$((ERRORS + 1))
fi

REAL_APACHE_MODULES="$(
    /usr/sbin/apachectl -M 2>&1
)"
REAL_APACHE_RC=$?

if (( REAL_APACHE_RC != 0 )); then
    echo "FAIL unable to inspect real Apache modules"
    printf '%s\n' "$REAL_APACHE_MODULES"
    ERRORS=$((ERRORS + 1))
elif grep -qE \
    '^[[:space:]]*proxy_http2_module[[:space:]]' \
    <<<"$REAL_APACHE_MODULES"
then
    echo "FAIL real Apache loads proxy_http2_module"
    ERRORS=$((ERRORS + 1))
else
    echo "OK   real Apache does not load proxy_http2_module"
fi

echo
echo '=== BUILD APACHE COMPATIBILITY VIEW ==='

BUILD_APACHE_MODULES="$(
    PATH="$BASE/lib:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        apachectl -M 2>&1
)"
BUILD_APACHE_RC=$?

if (( BUILD_APACHE_RC != 0 )); then
    echo "FAIL build wrapper apachectl -M failed"
    printf '%s\n' "$BUILD_APACHE_MODULES"
    ERRORS=$((ERRORS + 1))
elif grep -qE \
    '^[[:space:]]*proxy_http2_module[[:space:]]' \
    <<<"$BUILD_APACHE_MODULES"
then
    echo "OK   build wrapper exposes proxy_http2_module"
else
    echo "FAIL build wrapper does not expose proxy_http2_module"
    ERRORS=$((ERRORS + 1))
fi

echo
echo '=== GHOST SCAN ==='

"$BASE/sbin/colosseumbytes-tinycp-ghost-cleanup" --scan

echo
echo '=== RESULT ==='

if (( ERRORS == 0 )); then
    echo "BUILD VALIDATION: PASSED"
    exit 0
else
    echo "BUILD VALIDATION: FAILED ($ERRORS error(s))"
    exit 1
fi
