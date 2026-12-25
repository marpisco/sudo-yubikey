# sudo-yubikey

AGENTS.md is a symlink to this file. Edit CLAUDE.md only.

A POSIX `sh` script that adds a YubiKey touch (`pam_u2f`) to sudo, polkit, the login screen and the KDE lock screen on Linux.

## Commands

- `shellcheck setup-yubikey.sh tests/test.sh`
- `./tests/test.sh` (fake root through `TEST_ROOT`, needs no key and no root)

## Rules

- The password must always stay as the fallback. The key line is `sufficient` and sits directly above the first `@include common-auth`, `auth include` or `auth substack` line.
- `undo` must restore every file exactly. Extend the test when a new file is touched.
- Never run the script against the real system to test a change; use the tests.
- `/etc/u2f_mappings` stays root-owned, so a user process can't register its own key.
- The polkit sandbox needs both `char-hidraw` and `/dev/urandom`. The README explains why.
- Only list something as tested in the README once it was tried with a real key.
- Conventional Commits. No personal or machine details in the repo.
