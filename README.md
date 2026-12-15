# xrdp-tune

Fast RDP on a GPU-less budget VPS: Ubuntu 24.04 or 26.04, KDE Plasma or Xfce (X11), xrdp 0.10
with the GFX pipeline (Ubuntu package on 26.04, built from source on 24.04). Tuned for the Windows App client on Android (RFX Progressive,
no H.264 decode) and Windows mstsc (H.264 when xrdp is built with x264).

## Quick start

### VPS

1. Create a fresh VPS with Ubuntu 26.04 (see [Recommended providers](#recommended-providers))
   and SSH to it.
2. Install:

   ```
   git clone https://github.com/vmasdani/xrdp-tune
   cd xrdp-tune
   sudo ./install.sh
   ```

   It asks what to install, shows a review, and starts after `y`. Details:
   [Fresh install](#fresh-install).
3. Create a Cloudflare Tunnel and run its install command on the VPS. In the
   [Cloudflare Zero Trust dashboard](https://one.dash.cloudflare.com): **Networks** >
   **Tunnels** > **Create a tunnel** > **Cloudflared**, give it a name, pick Debian/Ubuntu
   64-bit, and run the install command it shows on the VPS (it installs `cloudflared` and
   runs `sudo cloudflared service install <token>`). Then add a public hostname for it:
   subdomain such as `ssh`, your domain, service type **SSH**, URL `localhost:22`. That
   hostname (`ssh.example.com`) is what the client scripts connect to.
4. Register an SSH key. Let a tool generate it; never type or paste a key together by hand.
   - **Bitwarden (preferred):** **New** > **SSH key**. The private key stays in the vault.
   - **ssh-keygen:** ECDSA P-384 is recommended: `ssh-keygen -t ecdsa -b 384`. Then import
     the private key into a Bitwarden SSH key item so it is not only on one machine.

   Add the public key line to `~/.ssh/authorized_keys` on the VPS. Step by step, with the
   Bitwarden SSH agent: [ssh-keys-only.md](ssh-keys-only.md).

### Client

**Android:**

1. Install [Termux from F-Droid](https://f-droid.org/packages/com.termux/), not from the
   Play Store: the Play Store build is outdated and its `cloudflared` is too old. Then
   `pkg install openssh cloudflared curl`.
2. Install the Windows App from the Play Store.
3. In Termux, get and run [termux-rdp-tunnel.sh](termux-rdp-tunnel.sh):

   ```
   curl -O https://raw.githubusercontent.com/vmasdani/xrdp-tune/main/termux-rdp-tunnel.sh
   chmod +x termux-rdp-tunnel.sh && ./termux-rdp-tunnel.sh
   ```

   On first connect it asks for the hostname from step 3, user, key and Cloudflare or
   direct. Leave Termux running, and set it to "Unrestricted" in Android's battery settings.
4. In the Windows App, add a PC at `127.0.0.1:3388` (the script's local port, not the VPS
   address) and log in with the desktop user's name and password on the VPS.

**Windows:**

1. Install `cloudflared` (`winget install Cloudflare.cloudflared`), then run
   [windows-rdp-tunnel.bat](windows-rdp-tunnel.bat) (double-click, or from Windows
   Terminal). It asks for the same settings on first connect.
2. Once the tunnel is up it opens Remote Desktop Connection with a tuned `xrdp-tune.rdp`.
   Log in with the desktop user's name and password on the VPS. Details:
   [From Windows](#from-windows).

Optional, to make the Windows client lighter. Run them in this order, each from an
administrator PowerShell, then restart Windows:

1. [Win11Debloat](https://github.com/Raphire/Win11Debloat): removes preinstalled apps and
   turns off ads and suggestions. The default mode is a good start.

   ```
   & ([scriptblock]::Create((irm "https://debloat.raphi.re/")))
   ```

2. [Chris Titus Tech WinUtil](https://github.com/ChrisTitusTech/winutil): Tweaks tab >
   **Standard** > apply. Skip the Ultimate Performance power plan on a laptop that runs on
   battery.

   ```
   irm "https://christitus.com/win" | iex
   ```

3. [misc/windows-thinclient.bat](misc/windows-thinclient.bat) last (double-click; it asks
   for administrator rights). It adds what the other two leave out: battery-aware power
   settings, the Connected Devices Platform, Wi-Fi Direct and Realtek Wi-Fi power saving
   off against
   [2-3 s freezes](#troubleshooting-periodic-2-3-s-rdp-freezes-on-wi-fi-connected-devices-platform),
   eMMC care. Details: [misc/README.md](misc/README.md#windows-thin-client).

Both one-liners download and run code from the internet as administrator; read the
projects first if you want to know what runs. Win11Debloat or WinUtil may block Location
through a policy, which `netsh wlan show interfaces` then needs for signal readings.

### Optional: hardening

Only after you have connected through the Cloudflare Tunnel at least once, and with one SSH
session kept open until the last check passes:

1. Close every inbound port on the VPS, 22 included, in the provider's firewall or security
   group (or `sudo ufw default deny incoming && sudo ufw enable`). `cloudflared` only connects
   out, so the tunnel keeps working. The provider's web console still gets you in if
   something breaks.
2. Turn off SSH password login: [ssh-keys-only.md](ssh-keys-only.md), step 5. Check with
   `sudo sshd -T | grep -i authentication`.
3. Put Cloudflare Access in front of the SSH hostname, so only you can even reach sshd:
   1. Zero Trust dashboard > **Access** > **Applications** > **Add an application** >
      **Self-hosted**.
   2. Name it (for example `ssh`), and under the application domain enter the SSH hostname
      from VPS step 3 (`ssh.example.com`).
   3. Add a policy: action **Allow**, include **Emails** = your own email address. Leave
      the login method on **One-time PIN** (a code by email) unless you have set up another
      identity provider.
   4. Save. No API token or extra permission is needed when you set it up in the dashboard.
      (Doing it with an API token instead needs **Account > Access: Apps and Policies >
      Edit**.)

   The client scripts detect Access by themselves: on the next connect they print one login
   URL, you open it and enter the emailed code, and the token is cached until it expires.
   Menu `3` logs in ahead of time.

### Everything else


| I want to | Go to |
|---|---|
| Know why a $10 VPS instead of a laptop | [Why this exists](#why-this-exists) |
| Pick a VPS | [Recommended providers](#recommended-providers) |
| Set up a new VPS | [Fresh install](#fresh-install), then [Security: RDP over SSH](#security-rdp-over-ssh) |
| Connect from an Android tablet | [termux-rdp-tunnel.sh](#security-rdp-over-ssh), [Client settings](#client-windows-app-on-android-tablet--keyboard--touchpad) |
| Connect from Windows | [windows-rdp-tunnel.bat](#from-windows) |
| Get H.264 (sharp and fast in mstsc) | [Windows thin client (H.264)](#windows-thin-client-h264) |
| Choose a cheap client machine | [The setup it is built for](#the-setup-it-is-built-for), [Windows thin client (H.264)](#windows-thin-client-h264) |
| Know what each script does | [Scripts](#scripts) |
| Fix a black screen after a restart | [After a manual restart](#after-a-manual-restart) |
| Check codec, nice levels, BBR | [Checks](#checks) |
| Fix 2-3 s freezes on a Wi-Fi client | [Troubleshooting: periodic RDP freezes on Wi-Fi](#troubleshooting-periodic-2-3-s-rdp-freezes-on-wi-fi-connected-devices-platform) |
| Tune a Windows thin client or gaming PC | [misc/](misc/README.md) |
| Tune an old Windows laptop | [laptop-windows/](laptop-windows/README.md) |
| Terminal tools, editor, browser access | [Rust CLI tools](#rust-cli-tools), [Editor: Lite XL](#editor-lite-xl), [Browser access (H.264)](#browser-access-h264) |
| Read the full change history | [Notes](#notes) |

## Why this exists

Efficiency while maintaining effectiveness.

A decent laptop today, 12 to 16 GB of RAM, costs about $1000 (IDR 17 million). A VPS that runs
this whole desktop costs about $10 a month (IDR 150k). Ten dollars a month is eight years of
rent before it matches the laptop's price tag, and by then the laptop has been replaced once,
probably twice.

It is the Grab/Uber versus owning-a-car argument. Owning the car feels better: it is yours, it
is always in the driveway, nobody else touched it. But you paid for it up front, you pay for
it while it sits idle, you pay when it breaks, and when it dies it takes everything in the
boot with it. Renting the ride means paying only for the trips you take, swapping the vehicle
the moment it stops working, and never once caring about the engine. For a developer, the
"trips" are terminals, an editor, a browser and a pile of coding agents. None of that needs
the car. It needs a good enough seat and a window.

The trade is real: there is network lag, and no internet means no work. The point of this repo
is to make the lag small enough that you stop noticing it, so the cheap option stays the
effective option. Every script here is one step of that.

Besides, it is cool. A $200 tablet on your lap, a whole Linux workstation behind it, and the
same desktop waiting for you on any screen you pick up next.

Longer version: [The $10/Month Dev Machine](https://vmasdani.my.id/blog/ten-dollar-dev-machine).

## The setup it is built for

A tablet used as a thin laptop: keyboard and touchpad first, touch as a fallback.

- **Client:** Samsung Galaxy Tab S7 running the Windows App, docked on a cheap floating-style
  cantilever ("magic") magnetic keyboard with a built-in touchpad.
- **Server:** a cheap VPS with no GPU. Everything renders in software on the CPU, so every
  pixel and every animation costs latency.
- **Workload:** AI coding and agent orchestration (terminals, editor, browser, many parallel
  agent sessions), or anything else that is mostly text. The desktop stays up on the VPS
  while the tablet disconnects and reconnects.

Choices that follow from this: flat dark theme and no effects (cheap to encode), keyboard
shortcuts for common actions, pointer mode for the touchpad rather than touch mode, clipboard kept (paste
screenshots and logs into AI chats), audio and drive redirection dropped.

![Tablet with a magnetic keyboard, a similar form factor](https://upload.wikimedia.org/wikipedia/commons/thumb/2/2d/Samsung_Galaxy_TabPro_S_%2823850808283%29.jpg/960px-Samsung_Galaxy_TabPro_S_%2823850808283%29.jpg)

<sub>Similar form factor (Galaxy TabPro S). Photo: Maurizio Pesce,
[CC BY 2.0](https://creativecommons.org/licenses/by/2.0/), via
[Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Samsung_Galaxy_TabPro_S_(23850808283).jpg).</sub>

## Windows thin client (H.264)

Windows' Remote Desktop client (mstsc) decodes H.264 in hardware. With xrdp built with x264
(`sudo env XRDP_BUILD=1 ./xrdp-setup.sh`), the desktop arrives as H.264 video instead of
RemoteFX: noticeably faster and sharp, the closest this gets to a local desktop. The Windows
App on Android has no H.264 decode and stays on RemoteFX.

Every Intel or AMD chip of the last decade has an H.264 decoder in its GPU, so a small
Windows laptop makes a very good thin client: entry level, 4 to 8 GB of RAM, eMMC storage,
a Celeron, Pentium Silver or N100/N200, the kind marketed for schools. The VPS does all the
work; the laptop only decodes video and sends keystrokes, and its battery lasts.
[misc/windows-thinclient.bat](misc/README.md#windows-thin-client) tunes it (battery-aware),
after Win11Debloat and Chris Titus Tech's WinUtil. Connect with
[windows-rdp-tunnel.bat](#from-windows).

Check the codec after connecting: `using x264 for software encoder` in the log (see
[Checks](#checks)). If the picture breaks into blocks and leftovers of old windows,
the H.264 bitrate is capped: `vbv_max_bitrate` and `vbv_buffer_size` under `[x264.default]`
in `/etc/xrdp/gfx.toml` must be `0` (current `xrdp-setup.sh` writes that).

## Recommended providers

Not an endorsement, and no affiliate links. These are budget providers that sell KVM VPS
plans big enough for this desktop. Prices were checked in October 2026, are the cheapest
advertised rate (often tied to a long term or an intro period), and change often: confirm on
the provider's site before you buy.

| Provider | Type | RAM | Processor | Price / mo |
|---|---|---|---|---|
| [Contabo](https://contabo.com/en/vps/) | Cloud VPS 4 (KVM) | 8 GB | 4 vCPU | €4.40 (24-month term), €5.50 monthly |
| [OVHcloud](https://us.ovhcloud.com/vps/) | VPS-1 (KVM) | 4 GB | 2 vCore | from $4.54 |
| [OVHcloud](https://us.ovhcloud.com/vps/) | VPS-2 (KVM) | 8 GB | 4 vCore | from $8.50 |
| [Hostinger](https://www.hostinger.com/vps-hosting) | KVM 2 | 8 GB | 2 vCPU, AMD EPYC | $8.99 intro, $14.99 renewal |
| [InterServer](https://www.interserver.net/vps/) | Linux VPS, 4 slices (KVM) | 8 GB | 4 cores | about $24 ($6 per slice of 1 core / 2 GB) |
| [SumoPod](https://sumopod.com/) | VPS (Tencent Cloud or Cloudeka), Jakarta or Singapore | 4 GB | 2 vCPU | about Rp 85k |
| [SumoPod](https://sumopod.com/) | VPS (Tencent Cloud or Cloudeka), Jakarta or Singapore | 8 GB | 2 vCPU | about Rp 150k |

**8 GB of RAM is plenty.** Linux with zram (`xrdp-zram.sh`, which `install.sh` offers)
compresses swapped-out pages in RAM with zstd, typically at 2:1 to 3:1 for desktop and
browser memory. An 8 GB box then holds Plasma, Brave, an editor and several coding agents
without touching the disk. 4 GB works for a lighter load.

Pick the region closest to you: round-trip time matters more than core count for how the
desktop feels. Cheap plans share CPUs, so run `./cpu-steal-check.sh` on a new box. If the
host takes a large share of the vCPU (long stalls, a high "taken by the host" percentage),
ask for a migration or move providers.

## Fresh install

```
git clone <this repo> xrdp-tune
cd xrdp-tune
sudo ./install.sh            # asks, desktop user defaults to the user who ran sudo
sudo ./install.sh someuser
sudo ./install.sh -y         # every default, no questions
```

`install.sh` asks what to install (desktop: KDE Plasma or Xfce, each tuning script, zram size
and compressor, disk swapfile size), with recommended sizes worked out from the machine's RAM: zram = RAM
(max 16 GB), swapfile = RAM / 2 (2 to 8 GB). Many VPS images already come with a swap; it is
detected and kept, and the installer offers an extra swapfile next to it (recommended only
when the existing one is below RAM / 2). It shows a review and starts only after `y`.
The chosen scripts run with `NO_RESTART=1`, swap first, then xrdp starts once.
On 24.04 it takes a while: Ubuntu only packages xrdp 0.9 there, so it builds xrdp and
xorgxrdp 0.10. On 26.04 it installs Ubuntu's xrdp 0.10.1 and xorgxrdp 0.10.2 with apt. That
build has no x264, so every client gets RFX; run `sudo env XRDP_BUILD=1 ./install.sh` to
build from source anyway (newer xrdp, H.264 for clients such as Windows mstsc). Put the
variable after `sudo env`: `XRDP_BUILD=1 sudo ...` is dropped by sudo, and apt runs again.

## KDE Plasma or Xfce

KDE Plasma is the default. Xfce is the lighter option: its core uses about 250 to 350 MB less
memory than Plasma's (about 470 MB PSS measured on the 11 GB box). Both get compositing and
animations off, so menus, popups and typing feel about the same: a keypress goes from xrdp
to Xorg to the app and never touches the window manager.

The one real latency gain is window drag. `xrdp-lean.sh` turns on xfwm4's wireframe move and
resize (`box_move`, `box_resize`): a drag only changes a thin outline per frame, then the
window redraws once on release. A live drag repaints the window and everything it uncovers on
every frame, which is the heaviest load RDP gets without a GPU.

What Xfce gives up: KRunner, Klipper's history (xfce4-clipman is simpler), Plasma's window
rules and shortcut editor. It is installed with `--no-install-recommends`, because the
recommends pull in lightdm, cups, pulseaudio, gnome-keyring, ibus and screen lockers.
Without gnome-keyring, Brave keeps cookies in its basic store (fixed key, not the OS keyring);
fine for a single-user VPS with a password manager such as Bitwarden.

The other scripts read the desktop from `~/.xsession` (`startxfce4` means Xfce), or from
`XRDP_DESKTOP=kde|xfce`, which `install.sh` passes on. Xfce settings are written straight into
`~/.config/xfce4/xfconf/` by `xfconf-set.py`, since `xfconf-query` needs a running session;
run the scripts while logged out of RDP, or they stop with a message.

**Switching an existing box:** Brave chooses its cookie and password encryption from the
desktop (kwallet under KDE, libsecret or basic under Xfce). Moving a profile across desktops
logs you out of every site. Start Brave with `--password-store=kwallet5` in both to keep it.
Step-by-step switch of an existing KDE box, without rebuilding xrdp:
[xfce-switch.md](xfce-switch.md).

## Security: RDP over SSH

> **Warning:** do not expose xrdp directly to the internet on a public VPS. Port 3389 open to
> the world gets scanned and brute-forced constantly. Tunnel RDP over SSH instead, which is
> more secure: block 3389 in the VPS firewall or provider security group and keep only SSH
> (22) open. `install.sh` prints the same warning when it finishes.

Windows App on Android, through Termux:

1. Install [Termux](https://f-droid.org/packages/com.termux/), then `pkg install openssh`.
2. Save the tunnel as `~/rdp.sh` in Termux and make it executable (`chmod +x ~/rdp.sh`):

   ```
   ssh -N -L 3389:127.0.0.1:3389 username@host
   ```

3. Run `./rdp.sh` and leave Termux open in the background.
4. In the Windows App, add a PC at `127.0.0.1:3389` (not the VPS address). The connection
   goes through the SSH tunnel to xrdp on the VPS.

SSH key login (`ssh-keygen` in Termux, `ssh-copy-id username@host`) avoids typing the
password on every connect.

**Frequent drops** (`Connection to ... closed by remote host`, `client_loop: send disconnect:
Broken pipe`): use [termux-rdp-tunnel.sh](termux-rdp-tunnel.sh) instead of `rdp.sh`. It
reconnects by itself, sends a keepalive every 15 s (`ServerAliveInterval=15`,
`ServerAliveCountMax=4`), takes a Termux wake lock, and works direct or through the
Cloudflare Tunnel. Menu at start: `1` connect, `2` config (edit, or delete/reset); no key
within 5 s connects. Config asks for hostname, user, key, local port (default 3388), target
port (default 3389) and Cloudflare or direct, on first connect too, and is kept in
`~/.config/termux-rdp-tunnel.conf` (the menu prints the path). Add the PC in Windows App at
`127.0.0.1:<local port>`. Set Termux to "Unrestricted" in Android's battery settings too.
No `tunnel error` in `journalctl -u cloudflared` on the VPS at the time of a drop means it
happened between the phone and Cloudflare, not on the VPS. Run once with `CF=0` to tell
Cloudflare apart from the phone's network.

### From Windows

[windows-rdp-tunnel.bat](windows-rdp-tunnel.bat) is the same tunnel for Windows: double-click
it or run it in Windows Terminal. Same menu (`1` connect, `2` config, `3` Cloudflare Access
login, `4` open Remote Desktop; no key within 5 s connects), same reconnect loop and 15 s
keepalive, direct or through the Cloudflare Tunnel. It uses Windows' built-in OpenSSH client;
Cloudflare mode also needs `winget install Cloudflare.cloudflared`. Config is kept in
`%APPDATA%\xrdp-tune\windows-rdp-tunnel.conf`. Once the tunnel is up it opens Remote Desktop
with a tuned `xrdp-tune.rdp` next to it (32-bit colour so H.264 stays on, LAN profile,
clipboard only), and keeps Windows from sleeping on idle while it runs.

### Protecting SSH

**Mandatory: key-only login, no passwords.** Turn SSH password login off, with the key kept in
Bitwarden: [ssh-keys-only.md](ssh-keys-only.md). `xrdp-fail2ban.sh` warns when password
login is still on. Check with `sudo sshd -T | grep -i authentication`.

On top of that, pick one of these two:

- **Cloudflare Tunnel (recommended).** `cloudflared` connects out to Cloudflare, so port 22
  can be closed in the firewall and nothing on the VPS is open to the internet. The catch is
  performance: every keystroke and frame goes through a Cloudflare data center, which adds
  latency, and the tunnel drops and reconnects when that data center is degraded (seen as
  `Application error 0x0 (remote)` or `timeout: no recent network activity` in
  `journalctl -u cloudflared`). A dropped connection ends the SSH session and the RDP tunnel
  inside it. Check [cloudflarestatus.com](https://www.cloudflarestatus.com) for the PoP the
  log shows (`location=sin17` = Singapore). Keep `cloudflared` current on both ends (the VPS
  log warns `Your version ... is outdated`; Termux: `pkg upgrade cloudflared`). If the VPS log
  keeps showing QUIC `timeout: no recent network activity`, add `--protocol http2` to
  `ExecStart` (`sudo systemctl edit --full cloudflared`): TCP instead of UDP.
- **fail2ban, with port 22 open.** Direct SSH, so no extra hop and no Cloudflare outages.
  `xrdp-fail2ban.sh` (offered by `install.sh`, default yes) bans an IP for 1 h after 5
  failures in 10 min, doubling for repeat offenders up to a week. Do not whitelist a VPN exit
  IP (NordVPN etc.) in `F2B_IGNOREIP`: strangers share it and it changes on reconnect.

Not needed behind the tunnel: with port 22 closed, fail2ban has nothing to ban. Answer `n`
to the fail2ban question in `install.sh` then.

## Scripts

| Script | What it does | Restarts xrdp |
|---|---|---|
| `install.sh` | Asks, reviews, then runs the chosen scripts below, one start at the end | yes |
| `xrdp-ugly.sh` | Looks for latency: Breeze Dark (KDE) or Adwaita-dark (Xfce) flat theme, solid black wallpaper, no window borders/shadows, fonts antialiased with hintfull and subpixel rgb, plain 24 px cursor, no clock seconds, notifications off | never |
| `xrdp-setup.sh` | Plasma or Xfce (`XRDP_DESKTOP=xfce`) + apps, xrdp 0.10 from apt (26.04+) or xrdp 0.10.6.1 + xorgxrdp 0.10.5 from source (24.04, or `XRDP_BUILD=1`), GFX (32 bpp), 4 MB TCP buffers, H.264 bitrate uncapped, startwm.sh, `.xsession`, compositing/animations off | yes, unless `NO_RESTART=1` |
| `xrdp-snappy.sh` | BBR, `tcp_notsent_lowat`, no slow start after idle, 60 fps frame interval | yes, unless `NO_RESTART=1` |
| `xrdp-lean.sh` | Channels down to clipboard + drdynvc, xrdp nice -10 / Xorg -5 / desktop 0, fq qdisc, AES-128-GCM first, LogLevel WARNING, no DPMS, 512 KB send buffer (experimental), 8 ms frame interval (experimental), remaining KDE effects and shadows off, or on Xfce wireframe window move/resize, no cursor blink, screen lockers hidden | never |
| `xrdp-flameshot.sh` | Installs Flameshot, binds Ctrl+Alt+Shift+P to `flameshot gui` (region select, Enter copies to the clipboard, which reaches the client). Applies at the next desktop login | never |
| `xrdp-brave.sh` | Brave from Brave's apt repo. Policies: hardware acceleration off, memory saver, no background mode, autoplay and site notifications off, Rewards/Tor/News/Talk/Leo/Playlist and telemetry off (VPN kept). Launcher flags: smooth scrolling off, reduced motion. Sets Brave as the default browser, ahead of Firefox or any other (mimeapps.list, KDE `BrowserApplication`, Xfce `helpers.rc`, `x-www-browser`). Applies at the next Brave start | never |
| `xrdp-firefox.sh` | Firefox .deb from Mozilla's apt repo (pinned over Ubuntu's snap transitional package, security updates via unattended-upgrades). Policies: hardware acceleration off, autoplay and new notification requests off, blank home and new tab, telemetry/studies/Pocket/recommendations off, [Auto Tab Discard](https://addons.mozilla.org/en-US/firefox/addon/auto-tab-discard/) installed (unloads idle tabs on a timer, like Brave's memory saver; preset to 10 minutes once more than 1 inactive tab is loaded; going back to a discarded tab reloads it, which can briefly freeze the picture on 2 vCPUs); default prefs: smooth scrolling off, reduced motion, tab unloading on low memory, 2 content processes, session saved every 60 s, local AI off, built-in VPN on. Applies at the next Firefox start. Never makes itself the default browser, so Brave stays first when both are installed. `install.sh` offers Brave (default) or Firefox | never |
| `xrdp-litexl.sh` | Lite XL 2.1.8 (official portable addons build, SHA-256 pinned) in `~/.local/lite-xl`, menu entry, `lite-xl` on the PATH. A plugin turns off animations and cursor blink. See [Editor](#editor-lite-xl) | never |
| `xrdp-zram.sh` | Compressed swap in RAM: zram0 (zstd, size = RAM, priority 100) via systemd-zram-generator, disk swapfile kept as overflow, zswap off, swappiness 180, page-cluster 0. Starts live, no reboot | never |
| `xfconf-set.py` | Helper for the Xfce branches: sets xfconf properties by editing the channel XML, no session needed | - |
| `xrdp-fail2ban.sh` | fail2ban for sshd (journal backend, `mode = aggressive`, ufw bans when ufw is active): 5 failures in 10 min = 1 h ban, doubling up to 1 week. Warns if SSH password login is still on. Config in `/etc/fail2ban/jail.d/xrdp-tune.local`. See [Protecting SSH](#protecting-ssh) | never |
| `xrdp-swapfile.sh` | Disk swapfile, default RAM / 2 (2 to 8 GB), overflow behind zram. Skips if a disk swap already exists, unless `--add` (extra file: `/swapfile2`, `/swapfile3`, ...); never resizes or removes one | never |
| `termux-rdp-tunnel.sh` | Runs on the phone (Termux), not the VPS: menu (1 connect, 2 config, 5 s to auto-connect), saved config in `~/.config/termux-rdp-tunnel.conf`, SSH tunnel to xrdp, reconnects by itself, 15 s keepalive, wake lock, direct or through Cloudflare Tunnel. See [Security: RDP over SSH](#security-rdp-over-ssh) | never |
| `windows-rdp-tunnel.bat` | Runs on a Windows client, not the VPS: the Windows twin of `termux-rdp-tunnel.sh`, plus a tuned `.rdp` file that opens once the tunnel is up. See [From Windows](#from-windows) | never |
| `rust-tools/rust-tools.sh` | ripgrep, fd, bat, zoxide (apt) plus Starship and Zellij (latest release), zoxide and Starship hooks in `~/.bashrc`. Not part of `install.sh`; see [rust-tools/README.md](rust-tools/README.md) | never |

Each script can run on its own on an existing box. All are idempotent and back up the files
they edit (`*.pre-snappy`, `*.pre-lean`, `*.pre-ugly`, `/root/xrdp-etc-backup-<timestamp>`).

## After a manual restart

Restarting xrdp also restarts xrdp-sesman. Running X sessions become orphaned and a
reconnect starts a second desktop session that hangs on a black screen. **Log out of RDP
before any restart.** Cleanup if it happens: `pgrep -a Xorg`, kill it, reconnect.

```
sudo systemctl daemon-reload && sudo systemctl restart xrdp
```

## Checks

```
ps -o pid,ni,comm -C xrdp,Xorg,xrdp-chansrv,plasmashell   # nice -10 / -5 / -5 / 0 (Xfce: xfwm4)
tc qdisc show dev eth0 | head -1                            # fq
sysctl net.ipv4.tcp_congestion_control                      # bbr
sudo grep -aiE 'gfx|rfx|h\.?264|codec' /var/log/xrdp.log | tail   # needs LogLevel=INFO
```

## Manual latency sacrifices (not scriptable)

- Client resolution 1024x640 instead of 1280x800: ~36% fewer pixels per frame. Biggest lever.
- Chrome: `chrome://flags` smooth scrolling off, reduce motion on, force dark mode on.
  `xrdp-brave.sh` and `xrdp-firefox.sh` turn smooth scrolling off and reduced motion on, plus policies.
- VS Code: minimap off, cursor blink off, smooth scrolling off, `terminal.integrated.gpuAcceleration` off.
- Colour depth stays 32 bpp: lower depth disables GFX and is slower, not faster.

## Client (Windows App on Android, tablet + keyboard + touchpad)

- Custom resolution 1280x800, scale 100%. Smaller resolution = biggest bandwidth win.
- Redirection: sound, storage, camera, microphone off. Clipboard on.
- Mouse mode "Mouse pointer", not touch. The keyboard's touchpad then drives a real pointer
  with exact clicks and hover; screen taps still work as clicks.
- Physical keyboard: Ctrl/Alt/Shift shortcuts reach the session (e.g. Ctrl+Alt+Shift+P for
  Flameshot). Combos that Android or One UI grab first never arrive; pick bindings around them.
- 5 GHz Wi-Fi. Colour depth must stay 32 bpp or GFX turns off.

## Troubleshooting: periodic 2-3 s RDP freezes on Wi-Fi (Connected Devices Platform)

**Symptom.** The RDP session (mstsc over the local SSH tunnel to xrdp) freezes for 2 to 3
seconds every few minutes while you are using it, then carries on as if nothing happened.
The freezes come in irregular bursts, sometimes three in half a minute, sometimes none for
an hour. Pinging the gateway shows the same thing: most replies take 1 to 2 ms, but now and
then one comes back after about 1100 to 3100 ms, and nothing is lost.

**Find out which side holds the packets.** Ping the router and an internet host such as
`1.1.1.1` side by side, once a second:

```powershell
while(1){ "{0} router={1} cf={2}" -f (Get-Date -f HH:mm:ss), (Test-Connection <gateway> -Count 1 -EA 0).ResponseTime, (Test-Connection 1.1.1.1 -Count 1 -EA 0).ResponseTime; sleep 1 }
```

Replace `<gateway>` with your router's address (`ipconfig` shows it as "Default Gateway").
For a clean comparison, run two `ping -n 180` windows at the same time instead. In the case
this section comes from, both spiked at the same instant with the same delay (2237 ms to the
router, 2238 ms to 1.1.1.1) and nothing was lost. The frames were held and then released
together, which points at the client's own Wi-Fi radio, not at the router or the internet
link. A spike on the router ping alone does not prove the router is at fault: that ping
crosses the same Wi-Fi link.

**Root cause: the Connected Devices Platform.** Windows' Connected Devices Platform (the
`CDPSvc` service and each user's `CDPUserSvc_xxxxx`) runs the cross-device features: sharing
across devices, Nearby sharing, cross-device resume, Phone Link. It keeps looking for nearby
devices over the Wi-Fi card, through the Wi-Fi Direct virtual adapters (Device Manager >
Network adapters, "Microsoft Wi-Fi Direct Virtual Adapter") and other discovery. While it
does, the card leaves your access point's channel for a moment; your traffic waits until it
comes back, then arrives all at once. This does not show up as a Windows background scan,
which is why a Wi-Fi trace of WLAN AutoConfig finds nothing. Turning off the individual
features is not enough: the services keep running, and Windows starts them again on demand
and at every boot. The freezes stopped only once the services were disabled.

Two related settings were turned off on the way and stay part of the fix, because each
appeared to help for a while: the Wi-Fi Direct virtual adapter, and the Realtek driver's
power saving (Leisure Power Save, hidden driver value `bLeisurePs=2`, and PCIe ASPM,
`PciASPM=5`, which let the radio and its PCIe link doze between bursts of traffic; Windows'
power plan does not reach them). Whether disabling the services alone would be enough was
not tested.

How it was narrowed down, in order:

| Wi-Fi Direct and cross-device settings | CDP services | Realtek power saving | Result |
|---|---|---|---|
| on | running | on (default) | freezes every few minutes |
| on | running | off | clean for 15 minutes, then a 3104 ms freeze |
| off, `CrossDeviceResume` stopped | running | off | 20 minutes of RDP use, 4605 pings at 250 ms, none over 300 ms |
| off, `CrossDeviceResume` back after a restart | running | on again | freezes back the next morning: 1149 ms, 3033 ms |
| off, cross-device and OneDrive resume off for good | running | off | freezes back |
| off | **stopped, then disabled** | off | no freezes: 5-minute check, 533 pings to the router, none lost, worst 12 ms |

The pattern is the CDP services: every setup with them running froze sooner or later, even
when it looked clean for 15 to 20 minutes.

**Not a Wi-Fi problem: pings to 1.1.1.1 that time out alone.** With the freezes gone, the
ping loop can still show `cf=` blank now and then while the router answers in 1 to 2 ms.
Cloudflare and some ISPs answer only so many pings, so a lone lost ping to one internet
host means nothing. Ping a second one such as `8.8.8.8` at the same time: only when both
drop together while the router answers is the internet line itself out (here once, for
about 12 s), and that is the ISP's side, not the laptop's.

**What was ruled out on the way.**

- Bluetooth. The 8821CE is a Wi-Fi and Bluetooth combo card, but the freezes continued with
  Bluetooth off.
- Windows WLAN AutoConfig background scans. An ETW trace of the
  `Microsoft-Windows-WLAN-AutoConfig` provider showed the scan firing every 60 s, and every
  one was discarded: "Discard this round of background scan because the current connection
  does not allow auto switch".
- Weak signal and the driver's own roaming scans. The signal was -57 to -63 dBm on a clean
  5 GHz channel (149, 6% utilisation), above the driver's roaming threshold of -70.
- Windows' own Wi-Fi power plan: the laptop was on the charger at max performance.

**Fix.** [misc/windows-thinclient.bat](misc/README.md#windows-thin-client) does all of it
(`$DisableWifiDirect` for the CDP services, Wi-Fi Direct and the cross-device features;
`$DisableRealtekWifiPowerSave` for the driver's power saving). By hand, in an elevated
(administrator) PowerShell:

```powershell
# 1. Wi-Fi Direct virtual adapters off (the ones actually present; leftovers are skipped)
Get-PnpDevice -FriendlyName 'Microsoft Wi-Fi Direct Virtual Adapter*' -PresentOnly |
    Where-Object Status -eq 'OK' | Disable-PnpDevice -Confirm:$false
# Sharing across devices, Nearby sharing, cross-device resume and OneDrive resume off
$cdp = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP'
$cdr = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration'
# Create keys only when missing: New-Item -Force on an existing key deletes its values
foreach ($k in $cdp, $cdr) { if (-not (Test-Path $k)) { New-Item $k -Force | Out-Null } }
Set-ItemProperty $cdp RomeSdkChannelUserAuthzPolicy 0 -Type DWord
Set-ItemProperty $cdp NearShareChannelUserAuthzPolicy 0 -Type DWord
Set-ItemProperty $cdr IsResumeAllowed 0 -Type DWord
Set-ItemProperty $cdr IsOneDriveResumeAllowed 0 -Type DWord
Stop-Process -Name CrossDeviceResume -Force -ErrorAction SilentlyContinue
# Connected Devices Platform off for good: policy, system service, per-user service template
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
if (-not (Test-Path $pol)) { New-Item $pol -Force | Out-Null }
Set-ItemProperty $pol EnableCdp 0 -Type DWord
Get-Service CDPUserSvc_* | Stop-Service -Force
Stop-Service CDPSvc -Force
Set-Service CDPSvc -StartupType Disabled
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\CDPUserSvc' Start 4 -Type DWord

# 2. Realtek power saving off: find the Wi-Fi adapter's driver key
$guid  = (Get-NetAdapter -Name Wi-Fi).InterfaceGuid
$class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$key   = Get-ChildItem $class -ErrorAction SilentlyContinue | Where-Object {
    (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $guid
} | Select-Object -First 1
Get-ItemProperty $key.PSPath -Name bLeisurePs, PciASPM   # note the old values
Set-ItemProperty $key.PSPath -Name bLeisurePs -Value '0'
Set-ItemProperty $key.PSPath -Name PciASPM -Value '0'
Restart-NetAdapter -Name Wi-Fi
```

Adjust `-Name Wi-Fi` if your adapter has another name (`Get-NetAdapter` lists them). Skip
part 2 if the key has no `bLeisurePs` value: that is not a Realtek driver with this setting.
Restarting the adapter drops Wi-Fi for a few seconds, which also ends the SSH tunnel; the
tunnel scripts reconnect by themselves. What you lose: casting to a TV or wireless display
(Miracast, Win+K), Nearby sharing, Mobile hotspot, Phone Link, picking up phone apps on the
PC, clipboard sync across devices, and some battery life on a laptop.

**Revert.** Put back the old values printed above (the defaults here were `bLeisurePs=2`,
`PciASPM=5`); `$key` comes from part 2 of the fix:

```powershell
Get-PnpDevice -FriendlyName 'Microsoft Wi-Fi Direct Virtual Adapter*' -PresentOnly |
    Enable-PnpDevice -Confirm:$false
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP' RomeSdkChannelUserAuthzPolicy 1 -Type DWord
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration' IsResumeAllowed 1 -Type DWord
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration' IsOneDriveResumeAllowed 1 -Type DWord
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' EnableCdp
Set-Service CDPSvc -StartupType Automatic
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\CDPUserSvc' Start 2 -Type DWord
Set-ItemProperty $key.PSPath -Name bLeisurePs -Value '2'
Set-ItemProperty $key.PSPath -Name PciASPM -Value '5'
Restart-NetAdapter -Name Wi-Fi
```

Restart Windows after reverting so the Connected Devices Platform services start again.

**Check after a restart.** Windows starts `CrossDeviceResume` again at boot unless
`IsResumeAllowed` is 0, and starts the Connected Devices Platform services (`CDPSvc`,
`CDPUserSvc_xxxxx`) on demand unless they are disabled. A driver update can bring the Wi-Fi
Direct adapter or the driver defaults back. Run the ping loop above during normal use; note
the time of any freeze.

**If it still freezes.** Turn off band steering ("Smart Connect") on the router, so it stops
nudging the laptop between its 2.4 and 5 GHz networks. Test once over Ethernet or a USB
Ethernet adapter: if the freezes stop, the cause is on the Wi-Fi side. The hardware fix for
a Realtek 8821CE is an Intel AX200 or AX210.

## Screenshots

`xrdp-flameshot.sh` binds **Ctrl+Alt+Shift+P** to `flameshot gui`. Drag a region, press Enter
(or Ctrl+C) to copy, then paste on the tablet or straight into an AI chat in the session.
On KDE the shortcut is stored as a Plasma "custom command" (`~/.local/share/applications/flameshot.desktop`
plus a `[flameshot.desktop]` group in `~/.config/kglobalshortcutsrc`). On Xfce it is an
application shortcut in `xfce4-keyboard-shortcuts.xml`, next to the default ones. Run the
script while logged out of RDP; a running session rewrites that file on logout.

## Editor: Lite XL

`xrdp-litexl.sh` installs Lite XL, a VS Code-like editor without Electron: file tree
(Ctrl+\\), Ctrl+P to open a file, Ctrl+Shift+P for commands, Ctrl+Shift+F to search the
project, a dark theme, and syntax highlighting for 100+ languages from the addons build. It
renders in software and redraws only the regions that change, so it is cheap over RDP. Zed
and Lapce need a GPU (on this box they redraw every frame on the CPU), and VSCodium is the
same Electron app as VS Code.

The script's settings live in `~/.config/lite-xl/plugins/xrdp_tune.lua` (no animations, no
cursor blink), so `~/.config/lite-xl/init.lua` stays yours. Put
`config.plugins.xrdp_tune = false` there to drop them. Change the theme with Ctrl+Shift+P,
"ui: settings", Colors.

## Browser access (H.264)

`xpra/xpra-shadow.sh` mirrors the running xrdp desktop to a browser tab over H.264 with
xpra's HTML5 client, next to xrdp. **Tried and not worth it:** noticeably laggier than xrdp
RFX on a GPU-less VPS. Kept as a record; reasons in [xpra/README.md](xpra/README.md).

## Rust CLI tools

`rust-tools/rust-tools.sh` installs ripgrep, fd, bat, zoxide, Starship and Zellij for the
terminal side of the workload. [rust-tools/README.md](rust-tools/README.md) covers usage,
latency notes for RDP, and how to tell coding agents (Claude Code, Codex, Gemini CLI) to
prefer these tools whenever they are installed.

## Old laptop on Windows

[laptop-windows/](laptop-windows/README.md) holds a lean tuning script for Windows 10/11 on an
old gaming laptop (Intel graphics plus a Fermi GeForce 820M), with WSL 2 for Linux. It
explains why Windows beats Linux on that hardware (no Fermi driver or Vulkan on Linux, so
no Counter-Strike 2) and why memory compression stays on.

## Misc: Windows thin client and gaming PC

[misc/](misc/README.md) holds two Windows scripts, not part of `install.sh`, one per machine:
`windows-thinclient.bat` for a small work laptop that only runs Remote Desktop, a browser and
Office (every speed tweak that keeps battery life; run after Win11Debloat and Chris Titus
Tech's WinUtil), and `windows-gaming.bat` for a dedicated gaming PC (frame rate first). Keep
the two machines separate.

## Notes

`xrdp-notes` holds the full history: what each change does, why, and how to roll it back.
`xrdp.ini.bak` is the original distro 0.9 config.
