#!/bin/sh
# Lets a YubiKey touch replace the password. The password keeps working as the fallback.
#   sudo ./setup-yubikey.sh        register the key, use it for sudo and the admin popup
#   sudo ./setup-yubikey.sh login  also use it for the login and lock screens
#   sudo ./setup-yubikey.sh undo   put everything back
set -eu
R="${TEST_ROOT:-}" # only used by tests/test.sh
MAP=/etc/u2f_mappings
LOGIN="sddm gdm-password lightdm kde" # login screens and the KDE lock screen, where present
ORIGIN=pam://sudo-yubikey # fixed, so renaming the computer does not break the key
LINE="auth sufficient pam_u2f.so authfile=$MAP origin=$ORIGIN appid=$ORIGIN cue"
DROPIN=$R/etc/systemd/system/polkit-agent-helper@.service.d

exists() { [ -f "$R/etc/pam.d/$1" ] || [ -f "$R/usr/lib/pam.d/$1" ]; }

add() { # adds the key check just before the password check
	f=$R/etc/pam.d/$1
	if [ ! -f "$f" ]; then
		exists "$1" || { echo "No PAM file for $1 on this system" >&2; exit 1; }
		cp "$R/usr/lib/pam.d/$1" "$f"
		touch "$f.created-by-yubikey"
	fi
	grep -q pam_u2f "$f" && return 0
	# "@include common-auth" on Debian and Ubuntu, "auth include|substack ..." elsewhere
	awk -v line="$LINE" '!done && (/^@include[ \t]+common-auth/ || /^auth[ \t]+(include|substack)[ \t]/) { print line; done = 1 } { print }' "$f" > "$f.new"
	grep -q pam_u2f "$f.new" || { rm "$f.new"; echo "No password check found in $f, left as it was" >&2; exit 1; }
	cat "$f.new" > "$f" # keeps the file's owner and permissions
	rm "$f.new"
	echo "Key enabled in $f"
}

install_packages() {
	if command -v apt-get >/dev/null; then apt-get install -y libpam-u2f pamu2fcfg
	elif command -v dnf >/dev/null; then dnf install -y pam-u2f pamu2fcfg
	elif command -v pacman >/dev/null; then pacman -S --needed --noconfirm pam-u2f
	else echo "Install pam-u2f and pamu2fcfg first" >&2; exit 1
	fi
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "Run it with sudo" >&2; exit 1; }

case "${1:-}" in
"")
	if [ ! -s "$R$MAP" ]; then
		command -v pamu2fcfg >/dev/null || install_packages
		echo "Touch the YubiKey when it blinks (it asks for the PIN first if the key has one)."
		pamu2fcfg -u "${SUDO_USER:?run it with sudo}" -o "$ORIGIN" -i "$ORIGIN" > "$MAP.new"
		[ -s "$MAP.new" ]
		chmod 644 "$MAP.new"
		mv "$MAP.new" "$MAP"
	fi
	# The popup's helper runs in a sandbox, so let it use USB keys and /dev/urandom (pam_u2f needs both)
	mkdir -p "$DROPIN"
	printf '[Service]\nPrivateDevices=no\nDeviceAllow=char-hidraw rw\nDeviceAllow=/dev/urandom r\n' > "$DROPIN/yubikey.conf"
	[ -n "$R" ] || systemctl daemon-reload
	add sudo
	add polkit-1
	echo "Done. Keep this terminal open and test in a new tab: sudo -k; sudo true"
	;;
login)
	[ -s "$R$MAP" ] || { echo "Register the key first: sudo $0" >&2; exit 1; }
	found=
	for s in $LOGIN; do
		if exists "$s"; then add "$s"; found=1; fi
	done
	[ -n "$found" ] || { echo "No supported login screen found" >&2; exit 1; }
	echo "Done. Test the lock screen first: press Enter with no password, then touch the key."
	;;
undo)
	for s in sudo polkit-1 $LOGIN; do
		f=$R/etc/pam.d/$s
		if [ -f "$f.created-by-yubikey" ]; then
			rm "$f" "$f.created-by-yubikey"
		elif [ -f "$f" ]; then
			sed -i "\|pam_u2f.so authfile=$MAP |d" "$f"
		fi
	done
	rm -f "$DROPIN/yubikey.conf" "$R$MAP"
	[ -n "$R" ] || systemctl daemon-reload
	echo "Undone."
	;;
*) echo "Usage: sudo $0 [login|undo]" >&2; exit 1 ;;
esac
