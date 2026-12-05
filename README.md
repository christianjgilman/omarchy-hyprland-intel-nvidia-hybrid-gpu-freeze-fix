# Omarchy / Hyprland hard freeze fix for Intel + NVIDIA hybrid laptops: ban the Intel iGPU, run everything on NVIDIA

On December 5, 2026 at 07:08 an MSI GE62VR 6RF running Omarchy froze solid while a video played full screen in the Spotify app, and the laptop would not boot from its SSD for about 9.5 hours. The cause sits in the Intel HD 530's software stack: the i915 kernel driver, which had already hung five times in the two days before, and Chromium, which was quietly decoding video on the Intel GPU for a monitor driven by the NVIDIA card. The fix bans the Intel GPU completely. The kernel refuses to load its driver, the Intel userspace drivers are uninstalled, and the compositor, OpenGL, Vulkan, VA-API video decode, mpv, Chromium and Electron all point at the GTX 1060. A check at every login confirms it and pops up a notification. The kernel is also set to print a trace and reboot after a lockup, instead of hanging forever with nothing in the log.

Everything below was applied and verified on the laptop on December 5, 2026, including after a reboot. All times are CET (UTC+1).

- [Does this match your problem?](#does-this-match-your-problem)
- [The machine](#the-machine)
- [What happened](#what-happened)
- [What the logs show](#what-the-logs-show)
- [Why the Intel GPU](#why-the-intel-gpu)
- [Why the earlier fixes did not stop it](#why-the-earlier-fixes-did-not-stop-it)
- [The fix, layer by layer](#the-fix-layer-by-layer)
- [Everything that was done, in order](#everything-that-was-done-in-order)
- [Verified after the reboot](#verified-after-the-reboot)
- [What it costs](#what-it-costs)
- [If it ever freezes again](#if-it-ever-freezes-again)
- [Install, re-apply or undo](#install-re-apply-or-undo)
- [Sources](#sources)

## Does this match your problem?

This repository is for Linux laptops with an Intel integrated GPU and an NVIDIA GPU (Optimus / hybrid graphics, no MUX) that freeze or crash under Hyprland. It was written on Omarchy (Arch Linux) with an Intel HD 530 (Skylake, i915) and a GTX 1060 Mobile (Pascal, nvidia-580xx), but the same failure applies to other Intel + NVIDIA laptops. Signs that match:

- The whole machine hard-freezes, often during video playback, and `journalctl -b -1` simply stops with no error, no kernel panic, no Oops, no lockup trace.
- The external monitors (on NVIDIA) freeze on their last frame while the laptop panel (on Intel) shows checkerboard blocks, colored squares, horizontal lines or static.
- After the freeze the laptop will not boot from its SSD for a while, but a USB installer boots fine.
- Kernel log lines like these:

```
i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
i915 0000:00:02.0: [drm] Hyprland[…] context reset due to GPU hang
i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland […]
[nvidia-drm] [GPU ID 0x00000100] Failed to map NvKmsKapiMemory
traps: Media[…] trap invalid opcode … in chromium
```

- Hyprland crashes (SIGABRT, aquamarine segfault) when the NVIDIA-driven external monitors are in use.
- `vainfo` shows the `Intel iHD driver`, meaning Chromium, Chrome apps (Spotify, YouTube "Install app" windows) and Electron apps decode video on the Intel GPU even though the monitor is on NVIDIA.

Keywords: Omarchy, Hyprland, aquamarine, Arch Linux, Wayland, Intel HD 530, Skylake, i915, xe, NVIDIA GTX 1060, Pascal, nvidia-580xx, 580.178.04, Optimus, PRIME, hybrid graphics, dual GPU, iGPU, dGPU, AQ_DRM_DEVICES, VA-API, NVDEC, libva-nvidia-driver, nvidia-vaapi-driver, Chromium, XWayland, ozone-platform, Limine, UKI, module_blacklist, hard freeze, system freeze, GPU hang, kernel lockup, crash with no logs.

## The machine

| | |
|---|---|
| Laptop | MSI GE62VR 6RF Apache Pro (MS-16JB), BIOS E16JBIMS.105 |
| CPU | Intel Core i7-6700HQ (Skylake-H), microcode 0xf0 |
| Integrated GPU | Intel HD Graphics 530, PCI `00:02.0`, `8086:191b`, driver `i915` (now banned) |
| Discrete GPU | NVIDIA GeForce GTX 1060 Mobile (GP106, Pascal), PCI `01:00.0`, `10de:1c20`; HDMI audio `01:00.1`, `10de:10f1` |
| NVIDIA driver | `nvidia-580xx-dkms` / `nvidia-580xx-utils` 580.178.04 |
| OS | Omarchy 4.5.0 on Arch Linux, kernel `linux-omarchy` 7.2.15-4 |
| Desktop | Hyprland 0.56.2 (Lua config), aquamarine 0.15.1, uwsm, mesa 26.2.5 |
| Boot | Limine 12.9.4 with unified kernel images (`limine-entry-tool`, `limine-update`), LUKS, btrfs, Plymouth 26.134.222 |
| Browser | Chromium 158.0.8127.107; Spotify installed as a Chromium app ("Install app") |
| Displays | Laptop panel `eDP-1` is wired to the Intel GPU. `HDMI-A-1` (Philips 27M2N3200, 180 Hz) and `DP-1` (Samsung, scale 1.25) are wired to the NVIDIA GPU. There is no MUX switch. |

## What happened

| When | What |
|---|---|
| Dec 4, 00:27–00:53 | Five Intel GPU hangs in two boots, each crashing Hyprland. Hyprland was rendering on the Intel GPU and copying every frame to the NVIDIA-driven monitors. |
| Dec 4, from 01:14 | Hyprland moved to render on NVIDIA (`AQ_DRM_DEVICES` NVIDIA first, Intel second), reported as [omarchy #10350](https://github.com/omacom/omarchy/issues/10350). No i915 hang was logged after that. |
| Dec 4, 05:00:37 and 05:07:15 | NVIDIA's driver logged `Failed to map NvKmsKapiMemory`, and each time a Chromium media thread died with an illegal-instruction trap (NVIDIA bug 5762513, see below). |
| Dec 4, 16:34 | The boot that froze started. |
| Dec 5, 07:03–07:07 | Normal use: mpv played at 07:03, voice dictation logged speech at 07:07:21. A video played full screen in the Spotify Chromium app on the Philips monitor. |
| **Dec 5, 07:08:09** | **Last journal line.** Both NVIDIA monitors froze on their last frame. The Intel-driven laptop panel showed red and black checkerboard blocks over the MSI logo, then horizontal static. |
| Dec 5, ~07:08–16:48 | SSD boots failed: a clean MSI logo for about a second, then lines, Caps Lock dead. The Omarchy USB installer booted fine right after a failed SSD boot. |
| Dec 5, 16:48 | The SSD booted normally. journald reported the previous journal "corrupted or uncleanly shut down". |
| Dec 5, 17:07–18:10 | Investigation and the fix in this repository. |
| Dec 5, 18:10 | Reboot into the NVIDIA-only setup. |
| Dec 5, 18:12 | Login check: "OK: Intel GPU unused, everything on NVIDIA". |

## What the logs show

Full excerpts are in [docs/evidence.md](docs/evidence.md).

**The freeze itself left no error line.** The boot ran from December 4 at 16:34 until **07:08:09.355 on December 5** and ends on a routine firewall line. The next routine line, due about 37 seconds later, never arrived. There was no i915, NVIDIA, lockup or hung-task message before it. There was no crash dump, and pstore was empty. At the time `kernel.hardlockup_panic`, `kernel.softlockup_panic` and `kernel.panic` were all `0`. With those settings a detected lockup means "the system will stay locked up" ([kernel lockup watchdogs](https://docs.kernel.org/admin-guide/lockup-watchdogs.html)), so any trace the kernel printed never reached the disk.

**The Intel driver had already hung five times.** On December 4 at 00:27, 00:32, 00:34, 00:39 and 00:53:

```
i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
i915 0000:00:02.0: [drm] Hyprland[1079] context reset due to GPU hang
i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [1079]
```

Each one was followed by a Hyprland abort (crash reports in `~/.cache/hyprland/`). It is the signature in [omarchy #10350](https://github.com/omacom/omarchy/issues/10350).

**Chromium hit NVIDIA's known Wayland bug twice.** On December 4:

```
05:00:37 [nvidia-drm] [GPU ID 0x00000100] Failed to map NvKmsKapiMemory 0x00000000b0cb3dff
05:00:37 traps: Media[39377] trap invalid opcode ... in chromium
05:07:15 [nvidia-drm] [GPU ID 0x00000100] Failed to map NvKmsKapiMemory 0x000000003fd97b48
05:07:15 traps: Media[364880] trap invalid opcode ... in chromium
```

**Chromium was decoding video on the Intel GPU.** `vainfo` on the Intel render node, which is what Chromium used, loaded `Intel iHD driver for Intel(R) Gen Graphics - 26.3.5` with H.264, VP9 and AV1 decode. The NVIDIA render node had no VA-API driver at all.

## Why the Intel GPU

Four separate things point at the Intel GPU's software stack.

1. **The Intel driver was already unstable on this setup.** It hung five times when Hyprland rendered on it for the NVIDIA monitors ([omarchy #10350](https://github.com/omacom/omarchy/issues/10350)).
2. **This chip's driver can freeze a whole machine without logging anything.** A laptop with the same i7-6700HQ, HD 530, nvidia-580xx 580.178.04 and linux-omarchy 7.2 hard-froze with "nothing is logged: the kernel log just stops", and `i915.enable_dc=0` fixed it ([omarchy #17097](https://github.com/omacom/omarchy/issues/17097)). An upstream report reads the same: "The journal ends mid-stream; there is no panic, Oops, NMI/hardlockup or vmcore" ([drm/i915 #17948](https://gitlab.freedesktop.org/drm/i915/kernel/-/issues/17948)). A Skylake driver commit describes a multi-monitor trigger: with "two external monitors … You'll get a few pipe underruns, and eventually the entire system will just freeze" ([torvalds/linux 656d1b89e5ff](https://github.com/torvalds/linux/commit/656d1b89e5ffb83036ab0e2a24be7558f34365c7)). A garbled Intel panel next to two frozen NVIDIA monitors matches that picture.
3. **Chromium was sending video work to the Intel GPU.** Chromium turns VA-API hardware decode on by default on Linux (`AcceleratedVideoDecoder`, `FEATURE_ENABLED_BY_DEFAULT`), and skips NVIDIA devices unless `VaapiOnNvidiaGPUs` is set ([media_switches.cc](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/media/base/media_switches.cc), [vaapi_wrapper.cc](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/media/gpu/vaapi/vaapi_wrapper.cc)). So the Spotify app's video, shown on an NVIDIA monitor, was decoded by the HD 530 and handed across to the NVIDIA card frame by frame. Moving Hyprland to NVIDIA had closed one Intel-to-NVIDIA path; Chromium kept a second one open.
4. **The SSD's boot path is the one that loads the Intel driver.** The USB installer booted where the SSD would not. What the SSD loads after the firmware logo is its own kernel and initramfs, and on Omarchy hybrids that initramfs brings up the Intel driver early, because "their iGPU still needs it for early KMS at the LUKS prompt" ([Omarchy hooks](https://github.com/omacom/omarchy/blob/v4.6.0/etc/mkinitcpio.conf.d/omarchy_hooks.conf)). That path is now gone.

## Why the earlier fixes did not stop it

Two fixes were tried on this laptop before this one, and it kept freezing.

| | [omarchy #3242](https://github.com/omacom/omarchy/issues/3242) | [omarchy #10350](https://github.com/omacom/omarchy/issues/10350) | This fix |
|---|---|---|---|
| When | Filed Nov 8, 2025; applied on this laptop's previous install by Sep 5, 2026 | Dec 4, 2026 | Dec 5, 2026 |
| What it changes | Stops the NVIDIA card from power-saving (`NVreg_DynamicPowerManagement=0x00`, udev `power/control=on`) | Hyprland renders on NVIDIA first; Intel stays as a second GPU | The Intel driver never loads, so nothing can run on the Intel GPU |
| Intel driver loaded | yes | yes | **no** |
| Intel drives the laptop panel, with its display power-saving on | yes | yes | **no** |
| Chromium decodes video on Intel | yes | yes | **no** |
| Hyprland renders on Intel | yes | no | **no** |

**#3242 fixes a cause this laptop's logs never show.** The reporter's freezes followed a loop of `pci_bus 0000:01: Allocating resources` lines while the NVIDIA card changed power states. On this install that line appears in 0 of 7 boots, the freeze boot included, and the freeze boot has no NVIDIA error at all. The GTX 1060 also never powers down by itself: the driver reports `Runtime D3 status: Disabled by default`, and `DynamicPowerManagement` is already `3`, which per NVIDIA's docs leaves runtime D3 off on pre-Turing GPUs ([580.178.04 README](https://download.nvidia.com/XFree86/Linux-x86_64/580.178.04/README/dynamicpowermanagement.html)). So the `0x00` modprobe line changes nothing on this card. Its udev rule costs nothing, so it is kept as layer 5.

**#10350 stopped the five i915 hangs, but it only moved Hyprland.** The December 5 freeze happened with it in place: i915 was still loaded, still drove the laptop panel with display power-saving on (the setting behind the silent freezes in [#17097](https://github.com/omacom/omarchy/issues/17097)), and Chromium still decoded video on the Intel GPU.

The journal on the current install starts December 3, so freezes from September to November can no longer be checked.

## The fix, layer by layer

Each layer works on its own, so if an update undoes one, the others still hold. Every file is in [`files/`](files), at the same path it has on the laptop (`files/home/` = `~`).

### Layer 1. The kernel never loads the Intel driver

**[`/etc/limine-entry-tool.d/90-freeze-fixes.conf`](files/etc/limine-entry-tool.d/90-freeze-fixes.conf)** adds to the kernel command line of every Limine boot entry:

```
module_blacklist=i915,xe snd_hda_core.gpu_bind=0 plymouth.use-simpledrm i915.enable_dc=0 i915.enable_psr=0 i915.enable_fbc=0 nmi_watchdog=panic softlockup_panic=1 panic=10
```

| Parameter | What it does | Source |
|---|---|---|
| `module_blacklist=i915,xe` | The kernel will "completely refuse to load the module", for both Intel GPU drivers (`xe` is the newer one) | [Arch wiki: blacklisting](https://wiki.archlinux.org/title/Kernel_module#Blacklisting), [kernel-parameters.txt](https://docs.kernel.org/admin-guide/kernel-parameters.html) |
| `snd_hda_core.gpu_bind=0` | Laptop audio on Skylake normally waits for i915 to bind (kernel 6.7+). With i915 gone it would wait and fail, so this tells it not to | [kernel commit 2e8c90386db4](https://github.com/torvalds/linux/commit/2e8c90386db48e425997ca644fa40876b2058b30), [sound/hda/core/i915.c](https://github.com/torvalds/linux/blob/v7.2/sound/hda/core/i915.c#L15-L18) |
| `plymouth.use-simpledrm` | Plymouth skips the firmware framebuffer (`simpledrm`) unless told to use it. With no Intel driver, that framebuffer is the only way to draw the LUKS password screen on the laptop panel | [ply-device-manager.c](https://gitlab.freedesktop.org/plymouth/plymouth/-/blob/26.134.222/src/libply-splash-core/ply-device-manager.c#L343-L358), [Fedora change](https://fedoraproject.org/wiki/Changes/PlymouthUseSimpledrm) |
| `i915.enable_dc=0 i915.enable_psr=0 i915.enable_fbc=0` | Only matter if the ban is ever lifted: no display power states, no panel self-refresh, no framebuffer compression on the HD 530 | [omarchy #17097](https://github.com/omacom/omarchy/issues/17097), [Arch wiki: Intel graphics](https://wiki.archlinux.org/title/Intel_graphics) |
| `nmi_watchdog=panic softlockup_panic=1 panic=10` | A hard or soft CPU lockup now prints its trace and reboots after 10 seconds instead of freezing with nothing logged | [kernel lockup watchdogs](https://docs.kernel.org/admin-guide/lockup-watchdogs.html) |

Built into both unified kernel images (`omarchy_linux-omarchy.efi` and `omarchy_linux.efi`) with `sudo limine-update`, and checked inside each image with `objcopy --only-section=.cmdline`.

**[`/etc/modprobe.d/ban-intel-gpu.conf`](files/etc/modprobe.d/ban-intel-gpu.conf)** is a second lock that also covers boot entries without the new command line (older snapshots):

```
blacklist i915
blacklist xe
install i915 /bin/false
install xe /bin/false
```

`blacklist` stops automatic loading; `install … /bin/false` also blocks a load that something asks for by name ([Arch wiki](https://wiki.archlinux.org/title/Kernel_module#Blacklisting)). `limine-update` rebuilt the initramfs, and `lsinitcpio` confirmed `etc/modprobe.d/ban-intel-gpu.conf` is inside it, so the ban is active from the very first second of boot.

### Layer 2. No Intel userspace driver is left to pick

```bash
sudo pacman -Rns --noconfirm vulkan-intel intel-media-driver vpl-gpu-rt
sudo pacman -S --needed libva-nvidia-driver libva-utils
```

- Removed: `vulkan-intel` (Intel's Vulkan driver), `intel-media-driver` (Intel's VA-API video driver, "iHD"), `vpl-gpu-rt` (Intel oneVPL video runtime), and with them their now-unused dependencies `intel-gmmlib` and `vulkan-mesa-implicit-layers`.
- Installed: `libva-nvidia-driver` 0.0.18 (VA-API on NVDEC, [nvidia-vaapi-driver](https://github.com/elFarto/nvidia-vaapi-driver), [Arch package](https://archlinux.org/packages/extra/x86_64/libva-nvidia-driver/)) and `libva-utils` (`vainfo`).
- `vainfo` on NVIDIA: `VA-API NVDEC driver [direct backend]` with MPEG-2, VC-1, H.264, JPEG, HEVC (8/10/12-bit) and VP9 decode. `vainfo` on the Intel node: `vaInitialize failed`.
- Omarchy will not put them back: `omarchy update` runs only pending migrations ([omarchy-update](https://github.com/omacom/omarchy/blob/v4.5.0/bin/omarchy-update)), and the two migrations that add Intel video packages ([1784401744](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1784401744.sh), [1793452544](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1793452544.sh)) have already run on this laptop. A reinstall would bring them back; run `install.sh` again after one.

### Layer 3. The desktop session is pinned to NVIDIA

**[`~/.config/uwsm/env-hyprland`](files/home/.config/uwsm/env-hyprland)** (read by uwsm before Hyprland starts):

```bash
_nvidia=$(readlink -f /dev/dri/by-path/pci-0000:01:00.0-card 2>/dev/null)
if [ -c "$_nvidia" ]; then
  export AQ_DRM_DEVICES="$_nvidia"          # Hyprland: NVIDIA card only, never Intel or simpledrm
fi
export __GLX_VENDOR_LIBRARY_NAME=nvidia     # OpenGL (GLX) for X11 apps under XWayland
export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json    # Vulkan: NVIDIA only
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json   # same, for older loaders
export LIBVA_DRIVER_NAME=nvidia             # VA-API video decode: NVIDIA
export NVD_BACKEND=direct                   # nvidia-vaapi-driver backend that works on 525+
```

- **`AQ_DRM_DEVICES`**: Hyprland's backend (aquamarine) opens every DRM card it finds unless this pins it ([aquamarine DRM.cpp](https://github.com/hyprwm/aquamarine/blob/v0.15.1/src/backend/drm/DRM.cpp#L121-L260), [Hyprland wiki: multi-GPU](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/extra/multi-gpu.md)). The card number (`card0`, `card1`…) changes between boots, so it is resolved at login from the card's fixed PCI path. The `/dev/dri/by-path/...` name itself can't go in the variable, because the colons in it are the list separator ([omarchy #8776](https://github.com/omacom/omarchy/issues/8776)). Before this, the value was `card1:card2` (NVIDIA first, Intel second), which kept Intel available as a second GPU.
- **`VK_DRIVER_FILES`** is the current name, **`VK_ICD_FILENAMES`** the old one ([Vulkan loader docs](https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderInterfaceArchitecture.md#table-of-debug-environment-variables)).
- **`NVD_BACKEND=direct`**: the nvidia-vaapi-driver README says "The EGL backend is broken on driver versions 525 or later" ([README](https://github.com/elFarto/nvidia-vaapi-driver#upstream-regressions)), but Omarchy's [`default/hypr/nvidia.lua`](https://github.com/omacom/omarchy/blob/v4.5.0/default/hypr/nvidia.lua) sets `egl` for Pascal cards.

**[`~/.config/hypr/hyprland.lua`](files/home/.config/hypr/nvidia-only.lua)**: Omarchy's `nvidia.lua` sets those variables again inside Hyprland, which would override the uwsm file for every app Hyprland launches. So the same values are set again at the very end of `hyprland.lua`, after Omarchy's defaults load, and they win:

```lua
hl.env("NVD_BACKEND", "direct")
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("VK_DRIVER_FILES", "/usr/share/vulkan/icd.d/nvidia_icd.json")
hl.env("VK_ICD_FILENAMES", "/usr/share/vulkan/icd.d/nvidia_icd.json")
```

Checked with `hyprctl reload` and `hyprctl configerrors` (no errors). The same values were also pushed into the running session with `systemctl --user set-environment` and `dbus-update-activation-environment --systemd`, so apps started before the reboot already got them.

### Layer 4. Each app that decodes or draws video is pointed at NVIDIA

**[`~/.config/chromium-flags.conf`](files/home/.config/chromium-flags.conf)** (Chromium and every Chromium app window, Spotify included). The old file was kept as `chromium-flags.conf.bak.<time>`.

```
--ozone-platform=x11
--password-store=gnome-libsecret
--enable-features=TouchpadOverscrollHistoryNavigation,OverlayScrollbar
--no-default-browser-check
--disable-gpu-memory-buffer-video-frames
--disable-accelerated-video-decode
```

- `--ozone-platform=x11` replaces `--ozone-platform=wayland` and `--ozone-platform-hint=wayland`. Chromium now draws on NVIDIA through XWayland, which avoids NVIDIA bug 5762513 (next section).
- `--disable-accelerated-video-decode` stops Chromium from starting VA-API at all ([gpu_main.cc](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/content/gpu/gpu_main.cc)). Video in Chromium decodes on the CPU, never on the Intel GPU. NVIDIA VA-API is not used in Chromium on purpose: Chromium blocks it by default because those drivers "do not support Chromium and can sometimes cause crashes" (crbug 1492880, [Chromium VA-API doc](https://chromium.googlesource.com/chromium/src/+/main/docs/gpu/vaapi.md)), and the driver's Chromium support is broken on this exact setup: the GPU process aborts on short videos with libva-nvidia-driver 0.0.18 + Hyprland 0.56.2 ([#474](https://github.com/elFarto/nvidia-vaapi-driver/issues/474)), and video decodes black on driver 580.178.04 ([#486](https://github.com/elFarto/nvidia-vaapi-driver/issues/486)).
- The other lines were already there.

**[`~/.config/electron-flags.conf`](files/home/.config/electron-flags.conf)**: `--disable-accelerated-video-decode` for Arch's Electron apps, which read this file ([Arch wiki: Electron](https://wiki.archlinux.org/title/Electron#Configuration_files)).

**[`~/.config/mpv/mpv.conf`](files/home/.config/mpv/mpv.conf)**: `hwdec=nvdec,nvdec-copy`. NVDEC is "the newest, and recommended method" on NVIDIA ([mpv manual](https://mpv.io/manual/stable/#options-hwdec)); `nvdec-copy` is the fallback.

#### Why Chromium runs through XWayland

Moving Chromium to NVIDIA brings in one known NVIDIA bug. In NVIDIA bug 5762513, Chromium on native Wayland triggers `Failed to map NvKmsKapiMemory` and a crash in Chromium's Media thread ([NVIDIA forum](https://forums.developer.nvidia.com/t/bug-report-wayland-only-dmaallocmapping-gm107-va-mapping-failures-does-not-reproduce-on-x11/353598)). This laptop logged exactly that on December 4 at 05:00:37 and 05:07:15. A GTX 1060 owner on the 580 driver found that `--disable-accelerated-video-decode` alone still failed, `--ozone-platform=x11` fixed it, and some episodes ended in "pointer freeze or severe desktop stalls" ([GTX 1060 report](https://forums.developer.nvidia.com/t/gtx-1060-580-196-07-chrome-wayland-reels-triggers-nvkms-mapping-failure-and-xid-32-xwayland-works/387610)). Hence both flags.

### Layer 5. The NVIDIA card is never put to sleep

**[`/etc/udev/rules.d/80-nvidia-pm.rules`](files/etc/udev/rules.d/80-nvidia-pm.rules)**:

```
ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x10de", TEST=="power/control", ATTR{power/control}="on"
```

Keeps the GTX 1060 and its HDMI audio function out of runtime suspend. Before this, the HDMI audio function `01:00.1` was runtime-suspended (`power/control=auto`). Pascal has no runtime D3 support in the 580 driver anyway ([NVIDIA 580 README](https://download.nvidia.com/XFree86/Linux-x86_64/580.95.05/README/dynamicpowermanagement.html)), and runtime power management of the NVIDIA functions is tied to random hard freezes on Intel + GTX 1060 laptops ([omarchy #3242](https://github.com/omacom/omarchy/issues/3242)). Applied live with `udevadm control --reload` and `udevadm trigger --subsystem-match=pci --attr-match=vendor=0x10de --action=add`.

### Layer 6. The laptop panel

The laptop panel is wired to the Intel GPU, so with the Intel driver banned the desktop runs only on the HDMI and Mini-DP monitors. The panel had already been turned off in Hyprland with Omarchy's own toggle (`omarchy-hyprland-monitor-internal off`, which writes `~/.local/state/omarchy/toggles/hypr/internal-monitor-disable.lua`). The firmware framebuffer (`simpledrm`) still drives it at boot, so the LUKS password screen shows there. After that it keeps its last picture at firmware brightness: there is no backlight device without i915 ([acpi_video.c](https://github.com/torvalds/linux/blob/v7.2/drivers/acpi/acpi_video.c#L2119-L2226)), and DPMS "only paints black on simpledrm" ([omarchy #21304](https://github.com/omacom/omarchy/issues/21304)). Closing the lid turns it off.

### Layer 7. A check at every login, and a trace on every lockup

**[`~/.local/bin/nvidia-only-check`](files/home/.local/bin/nvidia-only-check)**, run 30 seconds after each login by **[`~/.config/systemd/user/nvidia-only-check.service`](files/home/.config/systemd/user/nvidia-only-check.service)** (enabled with `systemctl --user enable nvidia-only-check.service`). It checks that:

- `i915` and `xe` are not loaded (`lsmod`);
- no DRM card belongs to `i915` or `xe` (`/sys/class/drm/card*/device/driver`);
- the NVIDIA card exists (`/dev/dri/by-path/pci-0000:01:00.0-card`);
- the running Hyprland has `AQ_DRM_DEVICES` = the NVIDIA card only, `LIBVA_DRIVER_NAME=nvidia` and `VK_DRIVER_FILES` = NVIDIA (`/proc/<Hyprland>/environ`);
- no process has an Intel GPU file open (`drm-driver:` in `/proc/*/fdinfo/*`).

It appends one line per login to `~/.local/state/nvidia-only-check.log` and shows a notification: "NVIDIA only ✓", or a critical "Intel GPU check FAILED" with the list.

**Lockup capture**: the panic settings from layer 1 were also set live with `sudo sysctl -w kernel.hardlockup_panic=1 kernel.softlockup_panic=1 kernel.panic=10`.

## Everything that was done, in order

December 5, 2026. Commands that change the system are shown in full.

| Time | Step |
|---|---|
| 17:07–17:12 | Read every boot's journal (`journalctl --list-boots`, `journalctl -b <n> -k`), the Hyprland crash reports, coredumps, pstore, `lspci`, PCI power states, Limine and modprobe config, Hyprland's environment and monitors. |
| 17:13 | Ran a 6 GB memory pass from Linux (`memtester 6G 1`): 0 failures. Added a Memtest86+ entry to the Limine menu. Both were removed at 18:09. |
| 17:19 | Wrote the first `90-freeze-fixes.conf` (`i915.enable_dc=0 i915.enable_psr=0 i915.enable_fbc=0 nmi_watchdog=panic softlockup_panic=1 panic=10`) and `80-nvidia-pm.rules`. `udevadm control --reload`, `udevadm trigger …`, `sysctl -w kernel.hardlockup_panic=1 kernel.softlockup_panic=1 kernel.panic=10`. |
| 17:20 | `sudo limine-update`; checked the new command line inside both UKIs. |
| 17:35 | Found Chromium's VA-API decode on the Intel GPU: `vainfo` on the Intel render node loaded `Intel iHD driver … 26.3.5`. Added `LIBVA_DRIVER_NAME=nvidia` to `env-hyprland`. |
| 17:44–17:46 | Ban: rewrote `90-freeze-fixes.conf` with `module_blacklist=i915,xe snd_hda_core.gpu_bind=0 plymouth.use-simpledrm` in front, wrote `ban-intel-gpu.conf`, ran `sudo limine-update`. |
| 17:47 | Checked both UKIs' command lines and the initramfs (`objcopy --only-section=.initrd`, `lsinitcpio`: `etc/modprobe.d/ban-intel-gpu.conf` present). |
| 17:47 | `sudo pacman -Rns --noconfirm vulkan-intel intel-media-driver vpl-gpu-rt`; installed `libva-nvidia-driver`. Tested `vainfo` with `NVD_BACKEND=direct` and `egl` on NVIDIA (both list H.264, HEVC, VP9); the Intel node now fails `vaInitialize`. |
| 17:47–17:48 | Rewrote `env-hyprland` for NVIDIA only. Wrote `nvidia-only-check` and its user service; `chmod +x`, `systemctl --user daemon-reload`, `systemctl --user enable nvidia-only-check.service`. Test run before the reboot correctly reported FAIL (i915 still loaded, Chromium holding the Intel GPU). |
| 17:48–17:55 | Wrote `mpv.conf`, `electron-flags.conf`; backed up and rewrote `chromium-flags.conf`; appended the `hl.env` block to `hyprland.lua`, `hyprctl reload`, `hyprctl configerrors` (none). Pushed the values into the running session with `systemctl --user set-environment` and `dbus-update-activation-environment --systemd`. |
| 18:09 | `sudo limine-entry-tool --remove-efi-path /boot/memtest86+/memtest86x64.efi --keep-files`; `sudo pacman -Rns --noconfirm memtest86+-efi memtester`. |
| 18:10 | `sync`, reboot. |
| 18:12 | Login check ran by itself: `OK: Intel GPU unused, everything on NVIDIA`. Full verification below. |

## Verified after the reboot

Boot of December 5, 18:11. Disk and partition IDs are left out.

```
$ cat /proc/cmdline
cryptdevice=<…> root=<…> … quiet splash … module_blacklist=i915,xe snd_hda_core.gpu_bind=0 plymouth.use-simpledrm i915.enable_dc=0 i915.enable_psr=0 i915.enable_fbc=0 nmi_watchdog=panic softlockup_panic=1 panic=10

$ lsmod | grep -E '^(i915|xe|nvidia|nvidia_drm|nvidia_modeset|nvidia_uvm|snd_hda_intel) '
snd_hda_intel          73728  2
nvidia_drm            163840  97
nvidia_uvm           4173824  0
nvidia_modeset       1941504  27 nvidia_drm
nvidia              111730688  631 nvidia_uvm,nvidia_drm,nvidia_modeset
(no i915, no xe)

$ DRM devices
card0 -> simple-framebuffer      (firmware framebuffer, laptop panel at boot only)
card1 -> nvidia
renderD128 -> nvidia             (the only render node; the Intel one no longer exists)

$ Hyprland's environment
AQ_DRM_DEVICES=/dev/dri/card1
LIBVA_DRIVER_NAME=nvidia
NVD_BACKEND=direct
VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json
VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
__GLX_VENDOR_LIBRARY_NAME=nvidia

$ sysctl kernel.hardlockup_panic kernel.softlockup_panic kernel.panic
kernel.hardlockup_panic = 1
kernel.softlockup_panic = 1
kernel.panic = 10

$ vainfo --display drm --device /dev/dri/renderD128
vainfo: Driver version: VA-API NVDEC driver [direct backend]
      VAProfileH264High / HEVCMain / HEVCMain10 / HEVCMain12 / VP9Profile0 / … : VAEntrypointVLD

$ pacman -Q vulkan-intel intel-media-driver vpl-gpu-rt libva-intel-driver intel-gmmlib
error: package '…' was not found   (all five)

$ hyprctl monitors
HDMI-A-1  Philips 27M2N3200   disabled: false
DP-1      Samsung             disabled: false

$ wpctl status (sinks)
Built-in Audio Analog Stereo     (laptop audio works without i915: gpu_bind=0)
JBL Quantum 360 Wireless
GP106 High Definition Audio Controller Digital Stereo (HDMI)

$ pgrep -a chromium | head -1
/usr/lib/chromium/chromium --ozone-platform=x11 … --disable-gpu-memory-buffer-video-frames --disable-accelerated-video-decode
$ pgrep -a Xwayland
Xwayland :0 -rootless …

$ cat ~/.local/state/nvidia-only-check.log
== 2026-12-05T18:12:03+01:00 boot …
OK: Intel GPU unused, everything on NVIDIA
```

Both UKIs (`/boot/EFI/Linux/omarchy_linux-omarchy.efi`, `/boot/EFI/Linux/omarchy_linux.efi`) carry the same command line. The kernel log of this boot has no i915 line except the blacklisted parameters, and no NVIDIA error. Two error lines that were already in earlier boots are unrelated to graphics: `Failed to start TPM SRK Setup` and a `ddcutil` read error on one monitor.

## What it costs

- **The laptop panel is out of the desktop.** It shows the boot password screen, then stays lit at firmware brightness; close the lid to turn it off. No external monitor means no desktop.
- **Chromium has no hardware video decode.** Video in Chromium and the Spotify app decodes on the CPU, never on Intel. AV1 decodes on the CPU on this card regardless, because NVDEC AV1 needs Ampere or newer ([Arch wiki](https://wiki.archlinux.org/title/Hardware_video_acceleration#NVIDIA_driver_only)). mpv still decodes on the GTX 1060.
- **Chromium windows may look slightly soft on the 1.25-scaled Samsung** under XWayland. The Arch wiki also notes that on NVIDIA the Chromium GPU process may "occasionally crash" under XWayland ([Arch wiki](https://wiki.archlinux.org/title/Chromium#Running_on_Xwayland)).
- **Idle power is a little higher.** The Intel driver is what puts the Intel chip into its RC6 sleep state ([intel_rc6.c](https://github.com/torvalds/linux/blob/v7.2/drivers/gpu/drm/i915/gt/intel_rc6.c)), so without it the chip cannot power down.
- **Omarchy 4.6.0 replaces Plymouth** with its own splash ([migration 1795834060](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1795834060.sh)). After that, `plymouth.use-simpledrm` does nothing. The new splash waits for a native card with a connected monitor and falls back to the firmware framebuffer if none appears ([splash session](https://github.com/omacom/omarchy/blob/v4.6.0/default/splash/session#L1-L90)). The ban is not affected.

## If it ever freezes again

The old setup turned a lockup into silence. The new one turns it into evidence: a lockup the kernel can detect now prints a trace and reboots after 10 seconds.

1. After the reboot, read the dead boot's kernel log: `journalctl -b -1 -k`. Look near the end for `soft lockup`, `hard LOCKUP`, `NVRM`, `Xid`, `nvidia-drm` or `NvKmsKapiMemory`.
2. Read `~/.local/state/nvidia-only-check.log`. A FAIL line means a layer slipped, most likely after an update. Run `./install.sh --dry-run` to see which one, then `./install.sh` to put it back.
3. An OK line plus NVIDIA mapping errors in the journal points to NVIDIA bug 5762513. Check that Chromium runs with `--ozone-platform=x11`: `pgrep -a chromium | head -1`.

## Install, re-apply or undo

The scripts re-create this exact setup, for example after an Omarchy reinstall. They check first and skip what is already in place, back up every file they replace as `<file>.bak.<unix time>`, and refuse to run on other hardware unless given `--force`. Run them as your normal user; they call `sudo` themselves.

```bash
git clone https://github.com/christianjgilman/omarchy-hyprland-intel-nvidia-hybrid-gpu-freeze-fix
cd omarchy-hyprland-intel-nvidia-hybrid-gpu-freeze-fix
./install.sh --dry-run    # what would change
./install.sh              # apply, then reboot
```

Lines that `install.sh` replaces in `chromium-flags.conf` and `mpv.conf` stay in the file as `# omarchy-gpu-freeze-crash-fix was: …` comments (Chromium's and mpv's readers skip `#` lines), and the lines it adds are listed in one `# … added: …` comment, so `uninstall.sh` can put each file back exactly. It also adds the Electron flag to any per-version `~/.config/electronNN-flags.conf`, because Arch's Electron launcher reads that file instead of `electron-flags.conf` when it exists.

Tested on the laptop: `./install.sh --dry-run` reports every item already in place. In a throwaway home folder, `install.sh --user-only`, a second run ("Nothing to do"), then `uninstall.sh --user-only` left every config file byte-for-byte as it started. Both scripts pass `shellcheck`.

`install.sh` also removes `libva-intel-driver` and `intel-compute-runtime` (Intel's older VA-API driver and its OpenCL runtime) if a reinstall brings them in; neither was installed on this laptop. Other options: `--user-only`, `--system-only`, `--force` (another Intel + NVIDIA laptop: the NVIDIA PCI address is detected and written into the files that name it).

To undo everything and give the Intel GPU back:

```bash
./uninstall.sh --dry-run
./uninstall.sh            # then reboot
```

By hand, each layer's undo is: delete `/etc/limine-entry-tool.d/90-freeze-fixes.conf` and `/etc/modprobe.d/ban-intel-gpu.conf`, then `sudo limine-update`; `sudo pacman -S vulkan-intel intel-media-driver vpl-gpu-rt`; delete the NVIDIA-only lines from `~/.config/uwsm/env-hyprland` and the end of `~/.config/hypr/hyprland.lua`; delete the added lines from the Chromium, Electron and mpv config; delete `/etc/udev/rules.d/80-nvidia-pm.rules`; `systemctl --user disable nvidia-only-check.service`; `sudo sysctl -w kernel.hardlockup_panic=0 kernel.softlockup_panic=0 kernel.panic=0`.

## Sources

Every source, grouped by topic: [docs/sources.md](docs/sources.md). Log excerpts: [docs/evidence.md](docs/evidence.md).
