#!/bin/bash
# Fresh Ubuntu 24.04 or 26.04 server: install KDE Plasma (X11) or Xfce + xrdp 0.10, with the
# tuning that made RDP smooth on a GPU-less VPS. xrdp comes from apt where Ubuntu packages 0.10
# (26.04 and later) and is built from source otherwise (24.04).
#
# Usage: sudo ./xrdp-setup.sh            (desktop user = the user who ran sudo)
#        sudo ./xrdp-setup.sh someuser
#        XRDP_DESKTOP=xfce sudo -E ./xrdp-setup.sh   (Xfce instead of KDE Plasma, the default)
#        NO_RESTART=1 sudo -E ./xrdp-setup.sh   (install.sh uses this; restart later)
#        sudo env XRDP_BUILD=1 ./xrdp-setup.sh   (build xrdp from source even when apt has 0.10;
#                                                 sudo drops a variable set before it)
#
# Result: xrdp 0.10.x + xorgxrdp 0.10.x, GFX pipeline (client negotiates H.264 or RFX Progressive),
# desktop compositing and animations off, larger TCP buffers.
# Restarting xrdp kills active RDP sessions.
set -euo pipefail

XRDP_VER=v0.10.6.1
XORGXRDP_VER=v0.10.5
SRC=/usr/local/src/xrdp-build
HERE=$(cd "$(dirname "$0")" && pwd)   # before the build steps cd away
DESKTOP_USER=${1:-${SUDO_USER:-}}
XRDP_DESKTOP=${XRDP_DESKTOP:-kde}

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root (sudo)." >&2
  exit 1
fi
case "$XRDP_DESKTOP" in
  kde|xfce) ;;
  *) echo "XRDP_DESKTOP must be kde or xfce." >&2; exit 1 ;;
esac
if [ -z "$DESKTOP_USER" ] || ! id "$DESKTOP_USER" >/dev/null 2>&1; then
  echo "Desktop user not found. Pass it as the first argument." >&2
  exit 1
fi
USER_HOME=$(getent passwd "$DESKTOP_USER" | cut -d: -f6)

apt-get update
if [ "$XRDP_DESKTOP" = xfce ]; then
  echo "== Installing Xfce (X11) and apps"
  # No recommends: they pull in lightdm (a display manager starting its own Xorg), cups,
  # pulseaudio (clashes with pipewire), gnome-keyring, ibus, light-locker and screensavers.
  # xfce4-clipman keeps the clipboard alive after the copying app exits (Klipper's job on KDE).
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    xfce4 xfce4-terminal mousepad xfce4-clipman
else
  echo "== Installing KDE Plasma (minimal, X11) and apps"
  # Plasma 6 (Ubuntu 26.04) moves startplasma-x11 into plasma-session-x11.
  KDE_X11=kwin-x11
  if apt-cache show plasma-session-x11 >/dev/null 2>&1; then KDE_X11="$KDE_X11 plasma-session-x11"; fi
  # shellcheck disable=SC2086
  DEBIAN_FRONTEND=noninteractive apt-get install -y \
    plasma-desktop plasma-workspace $KDE_X11 kde-config-screenlocker maliit-keyboard \
    konsole dolphin kate kde-spectacle
fi
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  dbus-x11 pipewire-module-xrdp \
  xserver-xorg-core x11-xserver-utils
# xserver-xorg-core: /usr/lib/xorg/Xorg itself (plus xkbcomp). xorgxrdp only adds modules
# to it; without it sesman fails with "X server could not be started".

# Ubuntu 26.04 and later package xrdp/xorgxrdp 0.10 (GFX included), so apt is enough there.
# Ubuntu 24.04 packages 0.9 (no GFX), so 0.10 is built from source. XRDP_BUILD=1 forces the
# source build on any release: newer xrdp, plus H.264 (the distro build has no x264).
XRDP_CANDIDATE=$(apt-cache policy xrdp | awk '/Candidate:/ {print $2}')
if [ "${XRDP_BUILD:-0}" != 1 ] && [ -n "$XRDP_CANDIDATE" ] && [ "$XRDP_CANDIDATE" != "(none)" ] &&
   dpkg --compare-versions "$XRDP_CANDIDATE" ge 0.10; then
  echo "== Installing xrdp $XRDP_CANDIDATE and xorgxrdp from the Ubuntu archive"
  DEBIAN_FRONTEND=noninteractive apt-get install -y xrdp xorgxrdp
else
  echo "== Installing xrdp build dependencies"
  apt-get install -y git build-essential autoconf automake libtool pkg-config nasm \
    libssl-dev libpam0g-dev libx11-dev libxfixes-dev libxrandr-dev libxkbfile-dev \
    libjpeg-dev libfuse3-dev libopus-dev libmp3lame-dev libx264-dev libpixman-1-dev \
    xserver-xorg-dev libepoxy-dev libgbm-dev libdrm-dev openssl

  # The distro packages conflict with the source build.
  if dpkg -l xrdp xorgxrdp 2>/dev/null | grep -q '^ii'; then
    echo "== Removing distro xrdp/xorgxrdp packages"
    systemctl stop xrdp xrdp-sesman 2>/dev/null || true
    if [ -d /etc/xrdp ]; then
      BAK=/root/xrdp-etc-backup-$(date +%Y%m%d-%H%M%S)
      cp -a /etc/xrdp "$BAK"
      echo "   /etc/xrdp backed up to $BAK"
    fi
    apt-get remove -y xrdp xorgxrdp
  fi

  echo "== Fetching sources"
  mkdir -p "$SRC"
  cd "$SRC"
  rm -rf xrdp xorgxrdp
  git clone --depth 1 --recursive --branch "$XRDP_VER" https://github.com/neutrinolabs/xrdp.git
  git clone --depth 1 --branch "$XORGXRDP_VER" https://github.com/neutrinolabs/xorgxrdp.git

  echo "== Building and installing xrdp $XRDP_VER"
  cd "$SRC/xrdp"
  ./bootstrap
  ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
    --enable-fuse --enable-jpeg --enable-opus --enable-mp3lame \
    --enable-pixman --enable-x264
  make -j"$(nproc)"
  make install
  ldconfig

  # xorgxrdp's configure needs xrdp.pc and headers from xrdp >= 0.10.2,
  # so it can only be built after the new xrdp is installed.
  echo "== Building and installing xorgxrdp $XORGXRDP_VER"
  cd "$SRC/xorgxrdp"
  ./bootstrap
  ./configure --prefix=/usr --sysconfdir=/etc
  make -j"$(nproc)"
  make install
fi

echo "== Configuring xrdp"
# TLS certificate, in case make install did not create one.
if [ ! -s /etc/xrdp/cert.pem ] || [ ! -s /etc/xrdp/key.pem ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$(hostname)" \
    -keyout /etc/xrdp/key.pem -out /etc/xrdp/cert.pem
  chmod 600 /etc/xrdp/key.pem /etc/xrdp/cert.pem
fi

# GFX needs 32 bpp (xrdp refuses GFX at 24). Bigger socket buffers help on WAN links.
sed -i -E \
  -e 's/^max_bpp=.*/max_bpp=32/' \
  -e 's/^#?tcp_send_buffer_bytes=.*/tcp_send_buffer_bytes=4194304/' \
  -e 's/^#?tcp_recv_buffer_bytes=.*/tcp_recv_buffer_bytes=4194304/' \
  /etc/xrdp/xrdp.ini

# H.264 bitrate: uncapped (0 = upstream default). An earlier version capped [x264.default] at
# 1.5 Mbps with a 150 kbit buffer. With that cap a big screen change (a window opening) is
# squeezed into one tiny frame, and xrdp sends a new frame only when the screen changes
# again, so the garbled image stays on a static screen. Writing 0 also undoes the old cap.
# The codec order stays H264, RFX so each client gets the best it can decode.
# The Ubuntu package is built without x264, so there every client gets RFX anyway.
[ -f /etc/xrdp/gfx.toml ] && sed -i -E '/^\[x264\.default\]/,/^\[/{
  s/^vbv_max_bitrate = .*/vbv_max_bitrate = 0/
  s/^vbv_buffer_size = .*/vbv_buffer_size = 0/
}' /etc/xrdp/gfx.toml

# Default sesman.ini runs the Xorg wrapper, which Xwrapper.config
# (allowed_users=console) refuses; use the real server like the distro package.
sed -i 's|^param=Xorg$|param=/usr/lib/xorg/Xorg|' /etc/xrdp/sesman.ini

if [ "$XRDP_DESKTOP" = xfce ]; then
  SESSION_DESKTOP=xfce CURRENT_DESKTOP=XFCE START_DESKTOP=startxfce4
else
  SESSION_DESKTOP=KDE CURRENT_DESKTOP=KDE START_DESKTOP=startplasma-x11
fi

cat > /etc/xrdp/startwm.sh <<EOF
#!/bin/sh

if [ -r /etc/profile ]; then
    . /etc/profile
fi

if [ -r ~/.profile ]; then
    . ~/.profile
fi

export XDG_SESSION_DESKTOP=$SESSION_DESKTOP
export XDG_CURRENT_DESKTOP=$CURRENT_DESKTOP
export XDG_SESSION_TYPE=x11

exec /etc/X11/Xsession
EOF
chmod 755 /etc/xrdp/startwm.sh

echo "== Raising kernel socket buffer limits"
printf 'net.core.wmem_max=8388608\nnet.core.rmem_max=8388608\n' > /etc/sysctl.d/90-xrdp.conf
sysctl -p /etc/sysctl.d/90-xrdp.conf

echo "== Configuring $XRDP_DESKTOP session for $DESKTOP_USER"
cat > "$USER_HOME/.xsession" <<EOF
#!/bin/sh

export XDG_SESSION_DESKTOP=$SESSION_DESKTOP
export XDG_CURRENT_DESKTOP=$CURRENT_DESKTOP
export XDG_SESSION_TYPE=x11

exec $START_DESKTOP
EOF
chown "$DESKTOP_USER:" "$USER_HOME/.xsession"
chmod 755 "$USER_HOME/.xsession"

# Without a GPU, the compositor runs in software (llvmpipe): extra CPU and extra redraws over RDP.
as_user() { sudo -u "$DESKTOP_USER" HOME="$USER_HOME" "$@"; }
if [ "$XRDP_DESKTOP" = xfce ]; then
  xfset() { as_user python3 -I - "$@" < "$HERE/xfconf-set.py"; }
  xfset xfwm4 /general/use_compositing bool false
  # Ubuntu's defaults name Greybird and elementary-xfce, which are recommends (not installed).
  # Adwaita ships with GTK, so widgets and panel icons render instead of falling back to blanks.
  xfset xsettings /Net/ThemeName string Adwaita /Net/IconThemeName string Adwaita
else
  # kwriteconfig6 on Plasma 6 (Ubuntu 26.04), kwriteconfig5 on Plasma 5 (Ubuntu 24.04).
  KWC=$(command -v kwriteconfig6 || echo kwriteconfig5)
  as_user "$KWC" --file kwinrc --group Compositing --key Enabled false
  as_user "$KWC" --file kwinrc --group Compositing --key AnimationSpeed 0
  as_user "$KWC" --file kwinrc --group Compositing --key LatencyPolicy Low
  as_user "$KWC" --file kdeglobals --group KDE --key AnimationDurationFactor 0
fi

systemctl daemon-reload
systemctl enable xrdp xrdp-sesman
if [ "${NO_RESTART:-0}" = 1 ]; then
  echo "== NO_RESTART=1: xrdp not (re)started"
else
  echo "== Starting services"
  systemctl restart xrdp-sesman xrdp
  sleep 2
  systemctl --no-pager --lines=5 status xrdp xrdp-sesman || true
fi

echo
xrdp --version | head -1
echo
echo "Done. Connect with an RDP client to port 3389 and pick the Xorg session."
echo "If a desktop session was already running for $DESKTOP_USER, log out and back in"
echo "so the compositing/animation settings apply."
echo "Check the codec after connecting:"
echo "  sudo grep -aiE 'gfx|rfx|h\\.?264|codec' /var/log/xrdp.log | tail -20"
