<picture><source media="(max-width: 767px)" srcset=".github/banner-narrow.svg"><img src=".github/banner.svg" alt="sudo-yubikey banner" width="100%"></picture>

# sudo-yubikey

Touch a YubiKey instead of typing your password on Linux: `sudo`, the admin popup, the lock screen and the login screen. Your password keeps working as the fallback.

[![CI](https://github.com/marpisco/sudo-yubikey/actions/workflows/ci.yml/badge.svg)](https://github.com/marpisco/sudo-yubikey/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/github/license/marpisco/sudo-yubikey)](LICENSE)

## What it is

One small shell script around [`pam_u2f`](https://developers.yubico.com/pam-u2f/). It also fixes the admin popup, which can't use a YubiKey out of the box on recent polkit versions ([why](#why-the-admin-popup-needs-a-fix)).

It needs a FIDO2/U2F key, systemd, and one user per computer.

### Where it works

| | Kubuntu 26.04 (Plasma 6.6, polkit 127) |
|---|---|
| `sudo` | Works |
| Admin popup (polkit) | Works |
| Lock screen (KDE) | Works |
| Login screen (SDDM) | Works, but leaves KWallet locked ([see below](#good-to-know)) |

**Other distributions:** the script also handles `apt`, `dnf` and `pacman`, the PAM layouts used by Debian, Fedora and Arch, and the GDM and LightDM login screens. None of that has been tried on a real system yet, so be careful and keep a root terminal open. Reports are welcome.

## Quick start

Read the script first: it changes how your computer checks passwords.

```bash
git clone https://github.com/marpisco/sudo-yubikey.git
cd sudo-yubikey
sudo ./setup-yubikey.sh
```

Enter the key's PIN if it asks, and touch the key when it blinks. **Keep that terminal open** and test in a new one:

```bash
sudo -k; sudo true
pkexec true
```

Once both work, add the lock and login screens:

```bash
sudo ./setup-yubikey.sh login
```

Test the lock screen before you log out: lock the computer, leave the password empty, press Enter and touch the key.

## Undo

```bash
sudo ./setup-yubikey.sh undo
```

This removes the key from every screen and deletes its registration. If you can't log in graphically, press Ctrl+Alt+F3 for a text login, which this script never changes, and run it there.

## Good to know

- **A touch is enough.** Nobody is asked for the PIN after registration, so anyone holding both the computer and the key can get admin rights.
- **Your keyring (KWallet or GNOME Keyring) stays locked** when you log in with only the key, because it is unlocked with your password. Its prompt can open behind other windows, and apps such as Discord may sign you out while it is locked. To type your password at login and keep the key everywhere else, remove the key from the login screen (SDDM here):

  ```bash
  sudo sed -i '/pam_u2f.so/d' /etc/pam.d/sddm
  ```
- **If you don't touch the key,** the password prompt appears once the touch times out. With the key unplugged, it should appear straight away.
- **Lost the key?** Your password still works. Run `undo` to remove the registration.
- **To register a different key,** run `undo` first, then set it up again.

## What it changes

| File | Change |
|---|---|
| `/etc/u2f_mappings` | The registered key (public data, owned by root) |
| `/etc/pam.d/sudo`, `/etc/pam.d/polkit-1` | One `pam_u2f` line above the password check |
| `/etc/pam.d/` `sddm`, `gdm-password`, `lightdm`, `kde` | The same line, only with `login` and only where they exist |
| `/etc/systemd/system/polkit-agent-helper@.service.d/yubikey.conf` | Lets the admin popup reach the key |

Files that exist only in `/usr/lib/pam.d` are copied to `/etc/pam.d` first. `undo` deletes those copies.

### Why the admin popup needs a fix

Polkit 127 checks passwords in a sandboxed service, `polkit-agent-helper@.service`. The sandbox blocks two things `pam_u2f` needs:

- the key itself, `/dev/hidraw*`
- `/dev/urandom`, which `pam_u2f` opens for random numbers

Without them, `pam_u2f` gives up at once and the popup asks for a password with no hint why. Allowing only `hidraw` isn't enough. The script adds:

```ini
[Service]
PrivateDevices=no
DeviceAllow=char-hidraw rw
DeviceAllow=/dev/urandom r
```

This loosens the sandbox a little: the helper can now open any `hidraw` device, not only the YubiKey.

## Development

```bash
shellcheck setup-yubikey.sh tests/test.sh
./tests/test.sh
```

The tests use a temporary folder in place of `/`, so they don't change your computer and don't need a key.

## Security

See [SECURITY.md](SECURITY.md).

## License

GNU GPL v3, see [LICENSE](LICENSE).
