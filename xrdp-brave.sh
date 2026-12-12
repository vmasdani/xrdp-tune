#!/bin/bash
# Brave browser from Brave's apt repo, tuned for a GPU-less VPS behind xrdp.
# Run: sudo ./xrdp-brave.sh [desktop-user]
# Never restarts xrdp. Close Brave first; policies and flags apply at its next start.
#
# Policies (/etc/brave/policies/managed/xrdp-tune.json, every user, see brave://policy):
#   hardware acceleration off   no GPU: skips the llvmpipe GL path, software compositor only
#   memory saver on, balanced   inactive tabs are discarded, RAM goes to the desktop instead
#   background mode off         no Brave processes left running after the last window closes
#   autoplay off, site notifications blocked, no promotions: fewer surprise frames
#   Rewards, Tor, News, Talk, Leo, local AI, Playlist off: no background services (VPN kept)
#   P3A, stats ping, Web Discovery off: less background traffic
# Flags (desktop-user's launcher, ~/.local/share/applications/brave-browser.desktop):
#   --disable-smooth-scrolling       one frame per scroll step, not an animated glide
#   --force-prefers-reduced-motion   sites that honour it drop their animations
# The flags only apply when Brave starts from the menu, taskbar or xdg-open, not when typed
# as `brave-browser` in a terminal.
# Default browser (desktop-user), over Firefox or any other browser already installed:
#   ~/.config/mimeapps.list        http, https, HTML open in brave-browser.desktop (xdg-open)
#   kdeglobals BrowserApplication  KDE's own default browser setting
#   ~/.config/xfce4/helpers.rc     Xfce's preferred web browser (exo-open), custom helper with flags
#   x-www-browser, gnome-www-browser alternatives set to Brave
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root (sudo)." >&2
  exit 1
fi
DESKTOP_USER=${1:-${SUDO_USER:-}}
if [ -z "$DESKTOP_USER" ] || ! id "$DESKTOP_USER" >/dev/null 2>&1; then
  echo "Desktop user not found. Pass it as the first argument." >&2
  exit 1
fi
USER_HOME=$(getent passwd "$DESKTOP_USER" | cut -d: -f6)
as_user() { sudo -u "$DESKTOP_USER" HOME="$USER_HOME" "$@"; }

echo "== Installing Brave (apt repo brave-browser-apt-release.s3.brave.com)"
# Same keyring and .sources file as Brave's own Linux install instructions.
DEBIAN_FRONTEND=noninteractive apt-get install -y curl
REPO=https://brave-browser-apt-release.s3.brave.com
curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg \
  "$REPO/brave-browser-archive-keyring.gpg"
curl -fsSLo /etc/apt/sources.list.d/brave-browser-release.sources \
  "$REPO/brave-browser.sources"
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y brave-browser

echo "== Policies: /etc/brave/policies/managed/xrdp-tune.json"
mkdir -p /etc/brave/policies/managed
cat > /etc/brave/policies/managed/xrdp-tune.json <<'EOF'
{
  "HardwareAccelerationModeEnabled": false,
  "HighEfficiencyModeEnabled": true,
  "MemorySaverModeSavings": 1,
  "BackgroundModeEnabled": false,
  "AutoplayAllowed": false,
  "DefaultNotificationsSetting": 2,
  "PromotionsEnabled": false,
  "BraveRewardsDisabled": true,
  "TorDisabled": true,
  "BraveNewsDisabled": true,
  "BraveTalkDisabled": true,
  "BraveAIChatEnabled": false,
  "BraveLocalAIEnabled": false,
  "BravePlaylistEnabled": false,
  "BraveP3AEnabled": false,
  "BraveStatsPingEnabled": false,
  "BraveWebDiscoveryEnabled": false
}
EOF
chmod 644 /etc/brave/policies/managed/xrdp-tune.json

echo "== Flags: launcher override for $DESKTOP_USER"
FLAGS="--disable-smooth-scrolling --force-prefers-reduced-motion"
APPS="$USER_HOME/.local/share/applications"
as_user mkdir -p "$APPS"
# A user .desktop file with the same name shadows the system one, taskbar pins included.
# Rerunning starts again from the system file, so the flags never stack.
for f in brave-browser.desktop com.brave.Browser.desktop; do
  [ -f "/usr/share/applications/$f" ] || continue
  sed -E "s|^(Exec=/usr/bin/brave-browser-stable)|\1 $FLAGS|" "/usr/share/applications/$f" \
    | as_user tee "$APPS/$f" >/dev/null
done

echo "== Default browser: Brave, for $DESKTOP_USER"
BRAVE_DESKTOP=brave-browser.desktop
[ -f "/usr/share/applications/$BRAVE_DESKTOP" ] || BRAVE_DESKTOP=com.brave.Browser.desktop
# No DE in the environment: xdg-mime writes ~/.config/mimeapps.list directly.
as_user mkdir -p "$USER_HOME/.config"
as_user env -u XDG_CURRENT_DESKTOP -u DESKTOP_SESSION -u KDE_FULL_SESSION xdg-mime default "$BRAVE_DESKTOP" \
  x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml
KWC=$(command -v kwriteconfig6 || command -v kwriteconfig5 || true)
if [ -n "$KWC" ]; then
  as_user "$KWC" --file kdeglobals --group General --key BrowserApplication "$BRAVE_DESKTOP"
fi
# Xfce's xdg-open hands URLs to exo-open, which ignores mimeapps.list and uses helpers.rc.
if command -v exo-open >/dev/null 2>&1 || command -v xfce4-session >/dev/null 2>&1; then
  HELPERS="$USER_HOME/.local/share/xfce4/helpers"
  as_user mkdir -p "$HELPERS" "$USER_HOME/.config/xfce4"
  as_user tee "$HELPERS/brave-xrdp-tune.desktop" >/dev/null <<EOF
[Desktop Entry]
NoDisplay=true
Version=1.0
Encoding=UTF-8
Type=X-XFCE-Helper
X-XFCE-Category=WebBrowser
X-XFCE-Binaries=brave-browser-stable;
X-XFCE-Commands=/usr/bin/brave-browser-stable $FLAGS
X-XFCE-CommandsWithParameter=/usr/bin/brave-browser-stable $FLAGS "%s"
Icon=brave-browser
Name=Brave
EOF
  RC="$USER_HOME/.config/xfce4/helpers.rc"
  as_user touch "$RC"
  if grep -q '^WebBrowser=' "$RC"; then
    as_user sed -i 's/^WebBrowser=.*/WebBrowser=brave-xrdp-tune/' "$RC"
  else
    echo WebBrowser=brave-xrdp-tune | as_user tee -a "$RC" >/dev/null
  fi
fi
for alt in x-www-browser gnome-www-browser; do
  update-alternatives --set "$alt" /usr/bin/brave-browser-stable >/dev/null 2>&1 || true
done

# Plasma launches from its sycoca cache, which still holds the old Exec line until rebuilt.
as_user "$(command -v kbuildsycoca6 || echo kbuildsycoca5)" >/dev/null 2>&1 || true

echo
brave-browser --version || true
echo "Done. Close Brave if it is running, then start it from the menu."
echo "Check: brave://policy lists the xrdp-tune policies, brave://version shows the flags,"
echo "  xdg-mime query default x-scheme-handler/https shows $BRAVE_DESKTOP."
echo "Rollback: rm /etc/brave/policies/managed/xrdp-tune.json"
echo "  ~/.local/share/applications/{brave-browser,com.brave.Browser}.desktop"
echo "  ~/.local/share/xfce4/helpers/brave-xrdp-tune.desktop; pick another default browser in"
echo "  the desktop's settings; update-alternatives --auto x-www-browser (and gnome-www-browser);"
echo "  apt-get remove brave-browser; rm /etc/apt/sources.list.d/brave-browser-release.sources."
