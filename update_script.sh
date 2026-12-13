#!/bin/bash

set -euo pipefail

echo "=== Starting System Update ==="

# Verify Mozilla Firefox repository is configured
echo "Checking Firefox repository..."

MOZILLA_SOURCE_CONFIGURED=false
for source_file in \
    /etc/apt/sources.list.d/mozilla.list \
    /etc/apt/sources.list.d/mozilla.sources; do
    if [[ -f "$source_file" ]] && grep -q 'packages.mozilla.org' "$source_file"; then
        MOZILLA_SOURCE_CONFIGURED=true
        break
    fi
done

if [[ "$MOZILLA_SOURCE_CONFIGURED" != true ]]; then
    echo "ERROR: Mozilla Firefox repository is not configured."
    echo "Run the installation script to restore Firefox configuration."
    exit 1
fi

# Keep Ubuntu's Thunderbird Snap transition package out of APT upgrades.
# Only write the preference file when it is missing or has changed.
THUNDERBIRD_APT_PIN_FILE=/etc/apt/preferences.d/mozilla-thunderbird
THUNDERBIRD_APT_PIN_CONTENT=$(cat <<'EOF'
Package: thunderbird
Pin: release o=Ubuntu
Pin-Priority: -1
EOF
)

if [[ ! -f "$THUNDERBIRD_APT_PIN_FILE" ]] ||
    [[ "$(<"$THUNDERBIRD_APT_PIN_FILE")" != "$THUNDERBIRD_APT_PIN_CONTENT" ]]; then
    printf '%s\n' "$THUNDERBIRD_APT_PIN_CONTENT" |
        sudo tee "$THUNDERBIRD_APT_PIN_FILE" >/dev/null
fi

THUNDERBIRD_INSTALLED=false
if dpkg-query -W -f='${Status}' thunderbird 2>/dev/null | grep -q 'install ok installed'; then
    THUNDERBIRD_INSTALLED=true
fi

THUNDERBIRD_SOURCE_CONFIGURED=false
for source_file in \
    /etc/apt/sources.list.d/thunderbird.list \
    /etc/apt/sources.list.d/thunderbird.sources; do
    if [[ -f "$source_file" ]] &&
        grep -q 'packages.mozilla.org/apt' "$source_file" &&
        grep -q 'thunderbird-deb' "$source_file"; then
        THUNDERBIRD_SOURCE_CONFIGURED=true
        break
    fi
done

sudo apt update

# Upgrade installed packages
echo "Upgrading packages..."
sudo apt upgrade -y

# Ensure Firefox remains installed from Mozilla repository
echo "Ensuring Mozilla Firefox is installed..."
sudo apt install -y firefox
sudo apt-mark manual firefox

# Upgrade only the installed Thunderbird APT package from Mozilla's repository.
# This script does not refresh or install the Thunderbird Snap.
if [[ "$THUNDERBIRD_INSTALLED" == true && "$THUNDERBIRD_SOURCE_CONFIGURED" == true ]]; then
    THUNDERBIRD_POLICY=$(apt-cache policy thunderbird)
    THUNDERBIRD_CANDIDATE=$(awk '/Candidate:/ { print $2; exit }' <<<"$THUNDERBIRD_POLICY")
    if [[ -z "$THUNDERBIRD_CANDIDATE" || "$THUNDERBIRD_CANDIDATE" == "(none)" ]] ||
        ! grep -Fq 'https://packages.mozilla.org/apt' <<<"$THUNDERBIRD_POLICY"; then
        echo "ERROR: Mozilla APT Thunderbird candidate is unavailable." >&2
        exit 1
    fi

    echo "Updating Thunderbird from Mozilla APT..."
    sudo apt install -y --only-upgrade thunderbird
    sudo apt-mark manual thunderbird
else
    echo "Skipping Thunderbird update: Mozilla APT Thunderbird is not installed and configured."
fi

# Automatically remove unused packages
echo "Removing unused packages..."
sudo apt autoremove -y

# Clean package cache
echo "Cleaning package cache..."
sudo apt autoclean -y

# Update Node.js (nvm)
if [ -d "$HOME/.nvm" ]; then
    export NVM_DIR="$HOME/.nvm"

    echo "Updating NVM..."
    curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh |
        NVM_DIR="$NVM_DIR" PROFILE=/dev/null bash

    [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

    echo "Updating Node.js (LTS)..."
    nvm install --lts >/dev/null
fi

echo "=== System Update Completed Successfully ==="
