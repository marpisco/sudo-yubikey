#!/bin/sh
# Runs setup-yubikey.sh against a fake root. Touches nothing on this computer and needs no key.
set -eu
cd "$(dirname "$0")/.."
TEST_ROOT=$(mktemp -d)
export TEST_ROOT
trap 'rm -rf "$TEST_ROOT"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }
key_first() { # the key line sits directly above the password line, once
	[ "$(grep -c pam_u2f "$1")" = 1 ] || fail "$1 should have one key line"
	grep -A1 pam_u2f "$1" | tail -n1 | grep -Eq '^(@include common-auth|auth (include|substack) )' || fail "$1 lost its password fallback"
}

mkdir -p "$TEST_ROOT/etc/pam.d" "$TEST_ROOT/usr/lib/pam.d"
for s in sudo sddm; do printf 'auth requisite pam_nologin.so\n@include common-auth\n' > "$TEST_ROOT/etc/pam.d/$s"; done
# Fedora and Arch style
printf 'auth required pam_env.so\nauth substack password-auth\nauth include postlogin\n' > "$TEST_ROOT/etc/pam.d/gdm-password"
for s in polkit-1 kde; do printf '@include common-auth\n@include common-account\n' > "$TEST_ROOT/usr/lib/pam.d/$s"; done
cp -r "$TEST_ROOT/etc/pam.d" "$TEST_ROOT/before"

if ./setup-yubikey.sh login >/dev/null 2>&1; then fail "login ran without a registered key"; fi

echo 'user:fake' > "$TEST_ROOT/etc/u2f_mappings"
./setup-yubikey.sh >/dev/null
./setup-yubikey.sh >/dev/null # running it twice must not add a second line
key_first "$TEST_ROOT/etc/pam.d/sudo"
key_first "$TEST_ROOT/etc/pam.d/polkit-1"
! grep -q pam_u2f "$TEST_ROOT/etc/pam.d/sddm" || fail "sddm changed without login"
for want in PrivateDevices=no 'DeviceAllow=char-hidraw rw' 'DeviceAllow=/dev/urandom r'; do
	grep -qxF "$want" "$TEST_ROOT/etc/systemd/system/polkit-agent-helper@.service.d/yubikey.conf" || fail "sandbox lacks $want"
done

./setup-yubikey.sh login >/dev/null
key_first "$TEST_ROOT/etc/pam.d/sddm"
key_first "$TEST_ROOT/etc/pam.d/kde"
key_first "$TEST_ROOT/etc/pam.d/gdm-password"

! [ -e "$TEST_ROOT/etc/pam.d/lightdm" ] || fail "created a file for a missing login screen"

./setup-yubikey.sh undo >/dev/null
diff -r "$TEST_ROOT/before" "$TEST_ROOT/etc/pam.d" || fail "undo did not restore the files"
[ ! -e "$TEST_ROOT/etc/u2f_mappings" ] || fail "undo left the key registered"
echo "All tests passed"
