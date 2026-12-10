#!/bin/bash
# Lets the current user run exactly `pmset -a disablesleep 0|1` without a password,
# so SleepToggle doesn't show an admin prompt on every toggle.
set -euo pipefail

USER_NAME="$(id -un)"
FILE="/etc/sudoers.d/sleeptoggle"
TMP="$(mktemp)"

cat > "$TMP" <<EOF
$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
EOF

visudo -cf "$TMP"
sudo install -m 0440 -o root -g wheel "$TMP" "$FILE"
rm -f "$TMP"
echo "Installed $FILE"
