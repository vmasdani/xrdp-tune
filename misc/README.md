# Misc: Windows machines around the VPS

Not part of `install.sh`. Two Windows scripts for the machines that sit next to the VPS
desktop, each with one job:

| Script | Machine | Goal |
|---|---|---|
| [windows-thinclient.bat](windows-thinclient.bat) | Small Windows 11 laptop used only for work | Every bit of speed for Remote Desktop, a browser and Office, battery life kept |
| [windows-gaming.bat](windows-gaming.bat) | Dedicated gaming PC | Frame rate and input latency first |

Keep the two machines separate. The gaming script trades battery life, power use and some
security (VBS optional) for frame rate. The thin-client script does the opposite.

Both are double-click `.bat` files: they ask for administrator rights, create a System
Restore point first (undo with `rstrui.exe`), and need a restart afterwards.

For the tunnel to the VPS from Windows, see
[windows-rdp-tunnel.bat](../windows-rdp-tunnel.bat) in the repo root.

## Windows thin client

### Why a small Windows laptop

Windows' Remote Desktop client (mstsc) decodes H.264 in hardware, so with xrdp built with
x264 (`sudo env XRDP_BUILD=1 ./xrdp-setup.sh`) the desktop arrives as H.264 video: much
sharper and faster than RemoteFX, and the client's CPU barely works. The Windows App on
Android has no H.264 decode and stays on RemoteFX.

Even the cheapest Intel or AMD chip has an H.264 decoder in its GPU. That makes an
entry-level Windows laptop a very good thin client: 4 to 8 GB of RAM, 64 to 128 GB of eMMC,
a Celeron, Pentium Silver or N100/N200, the kind marketed for schools. All the real work
runs on the VPS; the laptop only decodes video and sends keystrokes.

### Recommended order

On a fresh Windows 11 install:

1. **[Win11Debloat](https://github.com/Raphire/Win11Debloat)** removes the preinstalled apps
   (games, news, Xbox, Teams consumer, and so on) and turns off ads and suggestions. In an
   administrator PowerShell, the project's own one-liner:

   ```
   & ([scriptblock]::Create((irm "https://debloat.raphi.re/")))
   ```

   The default mode is a good start.

2. **[Chris Titus Tech WinUtil](https://github.com/ChrisTitusTech/winutil)** for the rest of
   the tweaks, also from an administrator PowerShell:

   ```
   irm "https://christitus.com/win" | iex
   ```

   In the Tweaks tab, pick "Standard" and apply. Skip the Ultimate Performance power plan
   on a laptop that runs on battery, and leave the Advanced tweaks unless you know what each
   one does.

3. **`windows-thinclient.bat`** last. It overlaps with both on purpose (every step is
   idempotent), and adds what they leave out: battery-aware power settings, eMMC care,
   memory compression kept on.

Both one-liners download and run code from the internet as administrator. They are widely
used open-source projects, but read the repository first if you want to know what runs.

### What `windows-thinclient.bat` does

- **Battery kept:** Balanced plan, not High or Ultimate Performance. On the charger only:
  Wi-Fi at max performance, no USB selective suspend, no PCIe link power saving. On battery,
  Wi-Fi saving goes from medium to low (`$WifiPowerSavingOnBattery`), since a dozing Wi-Fi
  card delays every RDP frame and keypress.
- **Wi-Fi Direct off:** the Wi-Fi Direct virtual adapters, cross-device resume (OneDrive
  resume too), sharing across devices, Nearby sharing, and the Connected Devices Platform
  under them: policy `EnableCdp=0`, `CDPSvc` disabled, and the `CDPUserSvc` template
  disabled so no per-user copy starts again. They take the Wi-Fi card off its channel now
  and then, which freezes RDP for 2 to 3 s (see [Troubleshooting](../README.md#troubleshooting-periodic-2-3-s-rdp-freezes-on-wi-fi-wi-fi-direct-and-power-saving)).
  The cost is casting to a TV or wireless display (Miracast, Win+K), Nearby sharing, Mobile
  hotspot, Phone Link and clipboard sync across devices; `$DisableWifiDirect = $false` keeps
  them.
- **Realtek Wi-Fi power saving off:** Leisure Power Save (`bLeisurePs`) and PCIe ASPM
  (`PciASPM`) in the Wi-Fi adapter's driver key, which the power plan does not reach. Needed
  together with Wi-Fi Direct off: either one alone still let freezes through. It prints the
  old values, applies after the restart, and skips cards whose driver has no `bLeisurePs`.
  Costs some battery; `$DisableRealtekWifiPowerSave = $false` keeps it.
- **Memory:** compression stays on, and so does SysMain, which runs it. On 4 to 8 GB the
  alternative is paging to eMMC, which is far slower.
- **CPU:** priority boost for the window in front (the Remote Desktop window).
- **Background load off:** background apps, telemetry and CEIP tasks, DiagTrack, WAP push,
  error reporting, maps, retail demo, fax, Windows Search indexing, Widgets, Copilot, Recall,
  web results in Start, tips and silently installed apps, Game Bar and background recording.
- **Redraws off:** animations, transparency, taskbar animations, menu delay.
- **eMMC:** no last-access timestamp writes, Storage Sense on, reserved storage off (about
  7 GB back), Windows Update does not upload to other PCs, temp files cleaned.
- **Defender:** stays on, scans at low priority and at most 20% CPU.
- **Browsers:** Edge sleeping tabs, no startup boost or background running; Chrome Memory
  Saver. Hardware acceleration stays on (a real GPU, unlike a VM).
- **Kept on by default** (settings at the top of the file): hibernation (a laptop hibernates
  at critical battery), Memory Integrity and VBS (security on a work machine).
- Printing, Bluetooth, sound, webcam, Wi-Fi and Windows Update keep working.

### Remote Desktop settings

`windows-rdp-tunnel.bat` writes a tuned `.rdp` file (32-bit colour, LAN profile, clipboard
only, no sound or drive redirection) and opens it once the tunnel is up. By hand, in mstsc:
Display > Colors **Highest Quality (32 bit)** (lower turns GFX and H.264 off), Experience >
**LAN**, Local Resources: clipboard only.

## Dedicated gaming machine

`windows-gaming.bat` (also as a [gist](https://gist.github.com/vmasdani/58e768c9fa4b49085e5816d9203265b2))
is for a Windows 11 gaming PC that does nothing else. It creates a restore point, then:
memory compression and page combining off, Ultimate Performance plan with no CPU
throttling, core parking or PCIe power saving, hibernation off, Game Mode on and Game DVR
off, hardware GPU scheduling, foreground and MMCSS priorities for games, mouse acceleration
off, Nagle off, telemetry and some services off (SysMain included), animations off, and
optionally Memory Integrity and VBS off (asks; it reduces security).

Not for the thin client: it ignores battery life, and turning off memory compression and
SysMain hurts a machine with 8 GB of RAM or less.
For an old gaming laptop with 4 to 8 GB, see [laptop-windows/](../laptop-windows/README.md)
instead.
