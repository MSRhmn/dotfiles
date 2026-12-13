#!/bin/bash

set -euo pipefail

INSTALL_PROFILE="full"
while (($#)); do
  case "$1" in
    --profile)
      if (($# < 2)); then
        echo "Error: --profile requires either 'light' or 'full'." >&2
        exit 2
      fi
      INSTALL_PROFILE="$2"
      shift 2
      ;;
    --help|-h)
      cat <<'EOF'
Usage: ./install_script.sh [--profile light|full]

Profiles:
  light  Install core terminal, Python, fonts, browser, and desktop task manager.
  full   Install the complete application setup (default).
EOF
      exit 0
      ;;
    *)
      echo "Error: unknown option '$1'." >&2
      echo "Usage: ./install_script.sh [--profile light|full]" >&2
      exit 2
      ;;
  esac
done

if [[ "$INSTALL_PROFILE" != "light" && "$INSTALL_PROFILE" != "full" ]]; then
  echo "Error: profile must be either 'light' or 'full'." >&2
  exit 2
fi

echo "=== Starting System Setup ==="
echo "Selected profile: $INSTALL_PROFILE"
sudo apt update
. /etc/os-release

# Detect the running desktop session, including common Xubuntu session names.
DESKTOP_ENV=$(printf '%s %s' "${XDG_CURRENT_DESKTOP:-}" "${DESKTOP_SESSION:-}" | tr '[:upper:]' '[:lower:]')

PACKAGES=(
  ca-certificates
  gnupg
  apt-transport-https
  curl
  git
  vim
  shfmt
  black
  python3-pip
  python3-venv
  tree
  dos2unix
  usb-creator-gtk
  fonts-firacode
  fonts-inter
  fonts-jetbrains-mono
  fonts-beng
  hunspell-bn
  hyphen-bn
  ibus-avro
  wget
  tmux
  htop
  ripgrep
  rclone
  fd-find
  fzf
  bat
  ncdu
  zip
  unzip
)

if [[ "$INSTALL_PROFILE" == "full" ]]; then
  PACKAGES+=(
    mpv
    vlc
    keepassxc
    deja-dup
    libreoffice
    qbittorrent
    mediainfo
    gparted
  )
fi

if [[ "$DESKTOP_ENV" == *gnome* ]]; then
  if [[ "$INSTALL_PROFILE" == "full" ]]; then
    PACKAGES+=(
      gnome-system-monitor
      gnome-tweaks
      gnome-calendar
    )
  fi
elif [[ "$DESKTOP_ENV" == *xfce* || "$DESKTOP_ENV" == *xubuntu* ]]; then
  PACKAGES+=(xfce4-taskmanager)
fi

echo "=== Installing $INSTALL_PROFILE Profile Packages ==="

MISSING_PACKAGES=()
for pkg in "${PACKAGES[@]}"; do
  if dpkg -s "$pkg" >/dev/null 2>&1; then
    echo "$pkg is already installed."
  else
    echo "Installing $pkg..."
    MISSING_PACKAGES+=("$pkg")
  fi
done

if ((${#MISSING_PACKAGES[@]} > 0)); then
  sudo apt install -y "${MISSING_PACKAGES[@]}"
else
  echo "All $INSTALL_PROFILE profile packages are already installed."
fi

# === Install Source Serif 4 ===
SOURCE_SERIF_VERSION="4.005R"
SOURCE_SERIF_FONT_DIR="$HOME/.local/share/fonts/source-serif-4"
SOURCE_SERIF_MARKER="$SOURCE_SERIF_FONT_DIR/.installed-version"

if [[ ! -f "$SOURCE_SERIF_MARKER" ]] ||
  [[ "$(<"$SOURCE_SERIF_MARKER")" != "$SOURCE_SERIF_VERSION" ]]; then
  SOURCE_SERIF_TMP_DIR=$(mktemp -d)
  SOURCE_SERIF_ARCHIVE="$SOURCE_SERIF_TMP_DIR/source-serif.zip"
  SOURCE_SERIF_URL="https://github.com/adobe-fonts/source-serif/releases/download/4.005R/source-serif-4.005_Desktop.zip"

  echo "Installing Source Serif $SOURCE_SERIF_VERSION..."
  curl -fL "$SOURCE_SERIF_URL" -o "$SOURCE_SERIF_ARCHIVE"
  unzip -q "$SOURCE_SERIF_ARCHIVE" -d "$SOURCE_SERIF_TMP_DIR"

  mapfile -d '' SOURCE_SERIF_TTF_FILES < <(
    find "$SOURCE_SERIF_TMP_DIR" -type f -name '*.ttf' -print0
  )
  if ((${#SOURCE_SERIF_TTF_FILES[@]} == 0)); then
    echo "Error: no TTF files found in the Source Serif archive." >&2
    exit 1
  fi

  install -d "$SOURCE_SERIF_FONT_DIR"
  install -m 0644 "${SOURCE_SERIF_TTF_FILES[@]}" "$SOURCE_SERIF_FONT_DIR/"
  printf '%s\n' "$SOURCE_SERIF_VERSION" >"$SOURCE_SERIF_MARKER"
  rm -rf -- "$SOURCE_SERIF_TMP_DIR"

  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f "$SOURCE_SERIF_FONT_DIR"
  fi
else
  echo "Source Serif $SOURCE_SERIF_VERSION is already installed."
fi

if [[ "$INSTALL_PROFILE" == "full" ]]; then
# === Install OBS Studio ===
# OBS publishes an official PPA for Ubuntu 26.04 and newer. Older supported
# Ubuntu releases use the package from their own archive.
if dpkg --compare-versions "$VERSION_ID" ge 26.04; then
  sudo apt install -y software-properties-common
  if ! grep -Rqs 'ppa.launchpadcontent.net/obsproject/obs-studio' /etc/apt/sources.list.d; then
    sudo add-apt-repository -y ppa:obsproject/obs-studio
    sudo apt update
  fi
fi
sudo apt install -y obs-studio

# === Install Dropbox ===
if ! dpkg -s dropbox >/dev/null 2>&1; then
  if [[ "$(dpkg --print-architecture)" == "amd64" ]]; then
    sudo install -d -m 0755 /etc/apt/keyrings
    curl -fsSL https://linux.dropbox.com/fedora/rpm-public-key.asc |
      sudo tee /etc/apt/keyrings/dropbox.asc >/dev/null
    sudo chmod 644 /etc/apt/keyrings/dropbox.asc

    if ! grep -Rqs 'linux.dropbox.com/ubuntu' /etc/apt/sources.list.d; then
      echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/dropbox.asc] https://linux.dropbox.com/ubuntu ${VERSION_CODENAME} main" |
        sudo tee /etc/apt/sources.list.d/dropbox.list >/dev/null
    fi

    sudo apt update
    sudo apt install -y dropbox
  else
    echo "Skipping Dropbox: the packaged desktop app is available for amd64 only."
  fi
fi

# === Install Syncthing ===
if ! dpkg -s syncthing >/dev/null 2>&1; then
  sudo install -d -m 0755 /etc/apt/keyrings
  curl -fsSL https://syncthing.net/release-key.gpg |
    sudo tee /etc/apt/keyrings/syncthing-archive-keyring.gpg >/dev/null
  sudo chmod 644 /etc/apt/keyrings/syncthing-archive-keyring.gpg

  if ! grep -Rqs 'apt.syncthing.net' /etc/apt/sources.list.d; then
    cat <<EOF | sudo tee /etc/apt/sources.list.d/syncthing.sources >/dev/null
Types: deb
URIs: https://apt.syncthing.net/
Suites: syncthing
Components: stable-v2
Signed-By: /etc/apt/keyrings/syncthing-archive-keyring.gpg
EOF
  fi

  sudo apt update
  sudo apt install -y syncthing
fi

# === Install Visual Studio Code ===
if ! command -v code >/dev/null 2>&1; then
  echo "Installing VS Code..."

  sudo mkdir -p /etc/apt/keyrings

  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc |
    sudo gpg --dearmor -o /etc/apt/keyrings/vscode.gpg

  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/vscode.gpg] https://packages.microsoft.com/repos/code stable main" |
    sudo tee /etc/apt/sources.list.d/vscode.list >/dev/null

  sudo apt update
  sudo apt install -y code
else
  echo "VS Code already installed."
fi

# === Install Brave ===
if ! command -v brave-browser >/dev/null 2>&1; then
  echo "=== Installing Brave Browser ==="

  sudo mkdir -p /etc/apt/keyrings

  curl -fsSLo /tmp/brave.key https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg

  sudo mv /tmp/brave.key /etc/apt/keyrings/brave-browser.gpg
  sudo chmod 644 /etc/apt/keyrings/brave-browser.gpg

  echo "deb [signed-by=/etc/apt/keyrings/brave-browser.gpg arch=amd64] https://brave-browser-apt-release.s3.brave.com/ stable main" |
    sudo tee /etc/apt/sources.list.d/brave-browser-release.list >/dev/null

  sudo apt update
  sudo apt install -y brave-browser
else
  echo "Brave already installed."
fi
fi

# === Install Firefox from Mozilla APT Repository ===

# Use Mozilla's current key format and configure its repository before
# removing the Snap. Pin Ubuntu's transitional package to prevent APT from
# reinstalling Firefox as a Snap.
sudo install -d -m 0755 /etc/apt/keyrings
wget -q https://packages.mozilla.org/apt/repo-signing-key.gpg -O- |
  sudo tee /etc/apt/keyrings/packages.mozilla.org.asc >/dev/null
sudo chmod 644 /etc/apt/keyrings/packages.mozilla.org.asc

if dpkg --compare-versions "$VERSION_ID" ge 26.04; then
  sudo rm -f /etc/apt/sources.list.d/mozilla.list
  cat <<EOF | sudo tee /etc/apt/sources.list.d/mozilla.sources >/dev/null
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Signed-By: /etc/apt/keyrings/packages.mozilla.org.asc
EOF
else
  sudo rm -f /etc/apt/sources.list.d/mozilla.sources
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" |
    sudo tee /etc/apt/sources.list.d/mozilla.list >/dev/null
fi

cat <<EOF | sudo tee /etc/apt/preferences.d/mozilla >/dev/null
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000

Package: firefox
Pin: release o=Ubuntu
Pin-Priority: -1

Package: thunderbird
Pin: release o=Ubuntu
Pin-Priority: -1
EOF

sudo apt update

# Remove Firefox Snap only after the APT pin and Mozilla package are available.
if command -v snap >/dev/null 2>&1 && snap list firefox >/dev/null 2>&1; then
  sudo snap remove --purge firefox
fi

# Install Firefox from Mozilla repository
sudo apt install -y firefox

# Prevent accidental removal by autoremove
sudo apt-mark manual firefox

echo "=== Mozilla Firefox installation verified ==="

if [[ "$INSTALL_PROFILE" == "full" ]]; then
# === Install Thunderbird from Mozilla APT Repository ===
# Use Mozilla's dedicated Thunderbird APT suite and block Ubuntu's Snap
# transition package before removing any installed Thunderbird Snap.
if dpkg --compare-versions "$VERSION_ID" ge 26.04; then
  sudo rm -f /etc/apt/sources.list.d/thunderbird.list
  cat <<EOF | sudo tee /etc/apt/sources.list.d/thunderbird.sources >/dev/null
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: thunderbird-deb
Components: main
Signed-By: /etc/apt/keyrings/packages.mozilla.org.asc
EOF
else
  sudo rm -f /etc/apt/sources.list.d/thunderbird.sources
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt thunderbird-deb main" |
    sudo tee /etc/apt/sources.list.d/thunderbird.list >/dev/null
fi

sudo apt update

THUNDERBIRD_POLICY=$(apt-cache policy thunderbird)
THUNDERBIRD_CANDIDATE=$(awk '/Candidate:/ { print $2; exit }' <<<"$THUNDERBIRD_POLICY")
if [[ -z "$THUNDERBIRD_CANDIDATE" || "$THUNDERBIRD_CANDIDATE" == "(none)" ]] ||
  ! grep -Fq 'https://packages.mozilla.org/apt' <<<"$THUNDERBIRD_POLICY"; then
  echo "Mozilla APT Thunderbird candidate is unavailable; leaving any Snap installed." >&2
  exit 1
fi

if command -v snap >/dev/null 2>&1 && snap list thunderbird >/dev/null 2>&1; then
  echo "Removing Thunderbird Snap while preserving its automatic Snap backup..."
  sudo snap remove thunderbird
fi

echo "Installing Thunderbird from Mozilla APT..."
sudo apt install -y thunderbird

THUNDERBIRD_INSTALLED=$(dpkg-query -W -f='${Version}' thunderbird 2>/dev/null || true)
if [[ "$THUNDERBIRD_INSTALLED" != "$THUNDERBIRD_CANDIDATE" ]]; then
  echo "Thunderbird APT installation could not be verified against Mozilla's repository." >&2
  exit 1
fi

sudo apt-mark manual thunderbird
echo "Mozilla APT Thunderbird installation verified."

# === Install nvm (Node Version Manager) ===
export NVM_DIR="$HOME/.nvm"

if [[ ! -s "$NVM_DIR/nvm.sh" ]]; then
  echo "Installing nvm..."
  curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh |
    NVM_DIR="$NVM_DIR" PROFILE=/dev/null bash
else
  echo "nvm is already installed."
fi

# Load nvm from its standard per-user location.
# shellcheck disable=SC1090
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  . "$NVM_DIR/nvm.sh"
else
  echo "NVM installation did not create $NVM_DIR/nvm.sh." >&2
  exit 1
fi

# Install Node.js LTS version if not already installed
if ! command -v node >/dev/null 2>&1; then
  echo "Installing Node.js LTS..."
  nvm install --lts
else
  echo "Node.js is already installed."
fi

# === Install Postman ===
if ! command -v postman >/dev/null 2>&1; then

  echo "=== Installing Postman ==="

  POSTMAN_TMP_DIR=$(mktemp -d)
  if ! wget -q https://dl.pstmn.io/download/latest/linux64 -O "$POSTMAN_TMP_DIR/postman.tar.gz"; then
    rm -rf -- "$POSTMAN_TMP_DIR"
    echo "Postman download failed; existing installation was left untouched." >&2
    exit 1
  fi

  POSTMAN_STAGE_DIR=$(sudo mktemp -d /opt/.postman-install.XXXXXX)
  if ! sudo tar -xzf "$POSTMAN_TMP_DIR/postman.tar.gz" -C "$POSTMAN_STAGE_DIR" ||
    ! sudo test -x "$POSTMAN_STAGE_DIR/Postman/Postman"; then
    sudo rm -rf -- "$POSTMAN_STAGE_DIR"
    rm -rf -- "$POSTMAN_TMP_DIR"
    echo "Postman archive is invalid; existing installation was left untouched." >&2
    exit 1
  fi

  POSTMAN_BACKUP_DIR=$(sudo mktemp -d /opt/.postman-backup.XXXXXX)
  POSTMAN_HAD_PREVIOUS=0
  if sudo test -e /opt/Postman; then
    if ! sudo mv -- /opt/Postman "$POSTMAN_BACKUP_DIR/Postman"; then
      sudo rm -rf -- "$POSTMAN_STAGE_DIR" "$POSTMAN_BACKUP_DIR"
      rm -rf -- "$POSTMAN_TMP_DIR"
      echo "Could not prepare the existing Postman installation; nothing was replaced." >&2
      exit 1
    fi
    POSTMAN_HAD_PREVIOUS=1
  fi

  if ! sudo mv -- "$POSTMAN_STAGE_DIR/Postman" /opt/Postman; then
    if [[ "$POSTMAN_HAD_PREVIOUS" == "1" ]] &&
      ! sudo mv -- "$POSTMAN_BACKUP_DIR/Postman" /opt/Postman; then
      sudo rm -rf -- "$POSTMAN_STAGE_DIR"
      rm -rf -- "$POSTMAN_TMP_DIR"
      echo "Postman update failed; the old installation remains at $POSTMAN_BACKUP_DIR/Postman." >&2
      exit 1
    fi
    sudo rm -rf -- "$POSTMAN_STAGE_DIR" "$POSTMAN_BACKUP_DIR"
    rm -rf -- "$POSTMAN_TMP_DIR"
    echo "Could not install Postman; cleanup is complete." >&2
    exit 1
  fi

  sudo rm -rf -- "$POSTMAN_STAGE_DIR" "$POSTMAN_BACKUP_DIR"
  rm -rf -- "$POSTMAN_TMP_DIR"

  sudo ln -sf /opt/Postman/Postman /usr/local/bin/postman

  cat <<EOF | sudo tee /usr/share/applications/postman.desktop >/dev/null
[Desktop Entry]
Name=Postman
Exec=postman
Icon=/opt/Postman/app/resources/app/assets/icon.png
Type=Application
Categories=Development;
EOF

else
  echo "Postman already installed."
fi

# === Install Obsidian ===
if ! dpkg -s obsidian >/dev/null 2>&1; then
  if [[ "$(dpkg --print-architecture)" == "amd64" ]]; then
    echo "=== Installing Obsidian ==="
    OBSIDIAN_RELEASE_INFO=$(
      curl -fsSL https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest |
        python3 -c 'import json, sys; asset=next(asset for asset in json.load(sys.stdin)["assets"] if asset["name"].startswith("obsidian_") and asset["name"].endswith("_amd64.deb")); print(asset["browser_download_url"], asset.get("digest", "").removeprefix("sha256:"), sep="\t")'
    )
    IFS=$'\t' read -r OBSIDIAN_DEB_URL OBSIDIAN_SHA256 <<< "$OBSIDIAN_RELEASE_INFO"
    OBSIDIAN_TMP_DIR=$(mktemp -d)
    if ! curl -fsSL "$OBSIDIAN_DEB_URL" -o "$OBSIDIAN_TMP_DIR/obsidian.deb" ||
      [[ ! "$OBSIDIAN_SHA256" =~ ^[[:xdigit:]]{64}$ ]] ||
      [[ "$(sha256sum "$OBSIDIAN_TMP_DIR/obsidian.deb" | awk '{print $1}')" != "$OBSIDIAN_SHA256" ]] ||
      [[ "$(dpkg-deb -f "$OBSIDIAN_TMP_DIR/obsidian.deb" Package 2>/dev/null)" != "obsidian" ]]; then
      rm -rf -- "$OBSIDIAN_TMP_DIR"
      echo "Obsidian download was invalid; installation stopped." >&2
      exit 1
    fi
    sudo apt install -y "$OBSIDIAN_TMP_DIR/obsidian.deb"
    rm -rf -- "$OBSIDIAN_TMP_DIR"
  else
    echo "Skipping Obsidian: this installer currently supports its amd64 .deb only."
  fi
fi

# === Install VeraCrypt ===
if ! dpkg -s veracrypt >/dev/null 2>&1; then
  if [[ "$(dpkg --print-architecture)" == "amd64" ]]; then
    VERACRYPT_DEB_URL=$(
      curl -fsSL https://veracrypt.io/en/Downloads.html |
        python3 -c 'import re, sys; page=sys.stdin.read(); version=re.escape(sys.argv[1]); match=re.search(r"https://github[.]com/veracrypt/VeraCrypt/releases/download/[^/]+/veracrypt-[^/]+-Ubuntu-" + version + r"-amd64[.]deb", page); print(match.group(0) if match else "")' "$VERSION_ID"
    )

    if [[ -n "$VERACRYPT_DEB_URL" ]]; then
      echo "=== Installing VeraCrypt ==="
      VERACRYPT_TMP_DIR=$(mktemp -d)
      export GNUPGHOME="$VERACRYPT_TMP_DIR/gnupg"
      mkdir -m 0700 "$GNUPGHOME"

      if ! curl -fsSL "$VERACRYPT_DEB_URL" -o "$VERACRYPT_TMP_DIR/veracrypt.deb" ||
        ! curl -fsSL "${VERACRYPT_DEB_URL}.sig" -o "$VERACRYPT_TMP_DIR/veracrypt.deb.sig" ||
        ! curl -fsSL https://amcrypto.jp/VeraCrypt/VeraCrypt_PGP_public_key.asc |
          gpg --batch --import; then
        rm -rf -- "$VERACRYPT_TMP_DIR"
        unset GNUPGHOME
        echo "Could not download VeraCrypt and its signing key." >&2
        exit 1
      fi

      VERACRYPT_FINGERPRINT=$(gpg --batch --with-colons --fingerprint | awk -F: '$1 == "fpr" {print $10; exit}')
      if [[ "$VERACRYPT_FINGERPRINT" != "5069A233D55A0EEB174A5FC3821ACD02680D16DE" ]] ||
        ! gpg --batch --verify "$VERACRYPT_TMP_DIR/veracrypt.deb.sig" "$VERACRYPT_TMP_DIR/veracrypt.deb" ||
        [[ "$(dpkg-deb -f "$VERACRYPT_TMP_DIR/veracrypt.deb" Package 2>/dev/null)" != "veracrypt" ]]; then
        rm -rf -- "$VERACRYPT_TMP_DIR"
        unset GNUPGHOME
        echo "VeraCrypt package signature or package metadata was invalid." >&2
        exit 1
      fi

      sudo apt install -y "$VERACRYPT_TMP_DIR/veracrypt.deb"
      rm -rf -- "$VERACRYPT_TMP_DIR"
      unset GNUPGHOME
    else
      echo "Skipping VeraCrypt: no official amd64 package is listed for Ubuntu $VERSION_ID."
    fi
  else
    echo "Skipping VeraCrypt: this installer currently supports its amd64 .deb only."
  fi
fi

# === Install ArtCraft Launcher ===
if ! dpkg -s artcraft-launcher >/dev/null 2>&1; then
  case "$(dpkg --print-architecture)" in
    amd64) ARTCRAFT_ARCH=x86_64 ;;
    arm64) ARTCRAFT_ARCH=aarch64 ;;
    *) ARTCRAFT_ARCH="" ;;
  esac

  if [[ -n "$ARTCRAFT_ARCH" ]]; then
    echo "=== Installing ArtCraft Launcher ==="
    ARTCRAFT_RELEASE_INFO=$(
      curl -fsSL https://api.github.com/repos/storytold/craft-launcher/releases/latest |
        python3 -c 'import json, sys; suffix="-linux-" + sys.argv[1] + ".deb"; asset=next(asset for asset in json.load(sys.stdin)["assets"] if asset["name"].startswith("artcraft-launcher-") and asset["name"].endswith(suffix)); print(asset["browser_download_url"], asset.get("digest", "").removeprefix("sha256:"), sep="\t")' "$ARTCRAFT_ARCH"
    )
    IFS=$'\t' read -r ARTCRAFT_DEB_URL ARTCRAFT_SHA256 <<< "$ARTCRAFT_RELEASE_INFO"
    ARTCRAFT_TMP_DIR=$(mktemp -d)
    if ! curl -fsSL "$ARTCRAFT_DEB_URL" -o "$ARTCRAFT_TMP_DIR/artcraft-launcher.deb" ||
      [[ ! "$ARTCRAFT_SHA256" =~ ^[[:xdigit:]]{64}$ ]] ||
      [[ "$(sha256sum "$ARTCRAFT_TMP_DIR/artcraft-launcher.deb" | awk '{print $1}')" != "$ARTCRAFT_SHA256" ]] ||
      [[ "$(dpkg-deb -f "$ARTCRAFT_TMP_DIR/artcraft-launcher.deb" Package 2>/dev/null)" != "artcraft-launcher" ]]; then
      rm -rf -- "$ARTCRAFT_TMP_DIR"
      echo "ArtCraft Launcher download was invalid; installation stopped." >&2
      exit 1
    fi
    sudo apt install -y "$ARTCRAFT_TMP_DIR/artcraft-launcher.deb"
    rm -rf -- "$ARTCRAFT_TMP_DIR"
  else
    echo "Skipping ArtCraft Launcher: no official .deb is available for this architecture."
  fi
fi

# === Install ChatGPT ===
if ! dpkg -s chatgpt >/dev/null 2>&1; then
  case "$(dpkg --print-architecture)" in
    amd64) CHATGPT_ARCH=amd64 ;;
    arm64) CHATGPT_ARCH=arm64 ;;
    *) CHATGPT_ARCH="" ;;
  esac

  if [[ "$ID" == "ubuntu" && ( "$VERSION_ID" == "24.04" || "$VERSION_ID" == "26.04" ) && -n "$CHATGPT_ARCH" ]]; then
    echo "=== Installing ChatGPT ==="
    CHATGPT_TMP_DIR=$(mktemp -d)
    if ! curl -fsSL "https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_${CHATGPT_ARCH}.deb" \
      -o "$CHATGPT_TMP_DIR/chatgpt.deb" ||
      [[ "$(dpkg-deb -f "$CHATGPT_TMP_DIR/chatgpt.deb" Package 2>/dev/null)" != "chatgpt" ]]; then
      rm -rf -- "$CHATGPT_TMP_DIR"
      echo "ChatGPT package download was invalid; installation stopped." >&2
      exit 1
    fi
    sudo apt install -y "$CHATGPT_TMP_DIR/chatgpt.deb"
    rm -rf -- "$CHATGPT_TMP_DIR"
    sudo apt update
  else
    echo "Skipping ChatGPT: the official package supports Ubuntu 24.04/26.04 on amd64 and arm64."
  fi
fi

# === Install Proton VPN ===
if ! dpkg -s proton-vpn-gnome-desktop >/dev/null 2>&1; then
  if [[ "$ID" == "ubuntu" && "$DESKTOP_ENV" == *gnome* ]]; then
    echo "=== Installing Proton VPN ==="
    PROTONVPN_TMP_DIR=$(mktemp -d)
    PROTONVPN_RELEASE_PACKAGE="$PROTONVPN_TMP_DIR/protonvpn-stable-release_1.0.10_all.deb"
    if ! curl -fsSL "https://repo.protonvpn.com/debian/dists/stable/main/binary-all/protonvpn-stable-release_1.0.10_all.deb" \
      -o "$PROTONVPN_RELEASE_PACKAGE" ||
      ! printf '%s  %s\n' "c8a9fffb4ebdd63db08ce7f11c9b0ac394064ae6a210feb9ab63a0f7d8d060a7" "$PROTONVPN_RELEASE_PACKAGE" |
        sha256sum --check --status ||
      [[ "$(dpkg-deb -f "$PROTONVPN_RELEASE_PACKAGE" Package 2>/dev/null)" != "protonvpn-stable-release" ]]; then
      rm -rf -- "$PROTONVPN_TMP_DIR"
      echo "Proton VPN repository package failed validation; installation stopped." >&2
      exit 1
    fi
    sudo apt install -y "$PROTONVPN_RELEASE_PACKAGE"
    rm -rf -- "$PROTONVPN_TMP_DIR"
    sudo apt update
    sudo apt install -y proton-vpn-gnome-desktop
  else
    echo "Skipping Proton VPN: the native GUI app is supported on Ubuntu GNOME."
  fi
fi

# Spotify's Linux client is optional and may not support every Ubuntu release.
# Opt in explicitly with INSTALL_SPOTIFY=1 when running this script.
if [[ "${INSTALL_SPOTIFY:-0}" == "1" ]]; then
  if dpkg-query -W -f='${Status}' spotify-client 2>/dev/null | grep -q 'install ok installed'; then
    echo "Spotify is already installed."
  else
    echo "=== Installing Spotify (optional) ==="
    sudo install -d -m 0755 /etc/apt/keyrings
    curl -fsSL https://download.spotify.com/debian/pubkey_5384CE82BA52C83A.asc |
      sudo gpg --dearmor --yes -o /etc/apt/keyrings/spotify.gpg
    sudo chmod 644 /etc/apt/keyrings/spotify.gpg
    echo "deb [signed-by=/etc/apt/keyrings/spotify.gpg] https://repository.spotify.com stable non-free" |
      sudo tee /etc/apt/sources.list.d/spotify.list >/dev/null

    if sudo apt update && sudo apt install -y spotify-client; then
      echo "Spotify installed."
    else
      echo "Spotify could not be installed for this Ubuntu release; continuing setup."
    fi
  fi
else
  echo "Skipping optional Spotify installation. Set INSTALL_SPOTIFY=1 to opt in."
fi
else
  echo "Skipping optional applications and development tools for the light profile."
fi

# Clean up unused packages
echo "Running autoremove to clean up..."
sudo apt autoremove -y
sudo apt autoclean -y

echo "=== Script completed successfully ==="
