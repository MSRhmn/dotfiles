#!/bin/bash

# === Show weekday in GNOME clock ===
gsettings set org.gnome.desktop.interface clock-show-weekday true
echo "✔ GNOME clock set to show weekday"

# === Set default editor (interactive) ===
echo "➤ To set the default terminal editor (e.g. nano, vim), you'll now be prompted:"
sudo update-alternatives --config editor

# === Enable click-to-minimize for GNOME dock ===
gsettings set org.gnome.shell.extensions.dash-to-dock click-action 'minimize'
echo "✔ GNOME dock set to minimize on click"

# === Suggest Bengali fonts (manual step) ===
echo "🔎 To search for Bengali fonts, run:"
echo "    apt-cache search bengali | grep font"
