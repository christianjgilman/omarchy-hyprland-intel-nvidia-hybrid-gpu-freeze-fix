# Log evidence

Read from the laptop's own journal on December 5, 2026 (`journalctl`, `sudo journalctl -k`). Times are CET. Network addresses, disk IDs, boot IDs and the machine ID are left out.

## Boots

```
IDX  FIRST ENTRY                LAST ENTRY
 -5  Thu 2026-12-03 23:21:54    Fri 2026-12-04 00:32:42   i915 hangs at 00:27, 00:32
 -4  Fri 2026-12-04 00:33:55    Fri 2026-12-04 01:13:53   i915 hangs at 00:34, 00:39, 00:53
 -3  Fri 2026-12-04 01:14:23    Fri 2026-12-04 16:33:26   Hyprland on NVIDIA first; NvKmsKapiMemory + Chromium traps at 05:00, 05:07
 -2  Fri 2026-12-04 16:34:20    Sat 2026-12-05 07:08:09   the freeze; last line 07:08:09.355
 -1  Sat 2026-12-05 16:48:38    Sat 2026-12-05 18:10:42   investigation and fix
  0  Sat 2026-12-05 18:11:14    …                         first boot with the Intel GPU banned
```

## The five Intel GPU hangs (December 4)

```
00:27:12 i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
00:27:12 i915 0000:00:02.0: [drm] Hyprland[1079] context reset due to GPU hang
00:27:12 i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [1079]
00:32:38 i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
00:32:38 i915 0000:00:02.0: [drm] Hyprland[111491] context reset due to GPU hang
00:32:38 i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [111491]
00:34:08 i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
00:34:08 i915 0000:00:02.0: [drm] Hyprland[1071] context reset due to GPU hang
00:34:08 i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [1071]
00:39:13 i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
00:39:13 i915 0000:00:02.0: [drm] Hyprland[4899] context reset due to GPU hang
00:39:13 i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [4899]
00:53:26 i915 0000:00:02.0: [drm] Resetting rcs0 for preemption time out
00:53:26 i915 0000:00:02.0: [drm] Hyprland[18803] context reset due to GPU hang
00:53:26 i915 0000:00:02.0: [drm] GPU HANG: ecode 9:1:85dffffb, in Hyprland [18803]
```

Each hang ended Hyprland with SIGABRT (`~/.cache/hyprland/hyprlandCrashReport*.txt`). Same signature as [omarchy #10350](https://github.com/omacom/omarchy/issues/10350). From boot -3 on, Hyprland rendered on NVIDIA first and no i915 hang was logged again.

## NVIDIA bug 5762513 hits Chromium (December 4)

```
05:00:37 kernel: [drm:__nv_drm_gem_nvkms_mmap [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100] Failed to map NvKmsKapiMemory 0x00000000b0cb3dff
05:00:37 kernel: traps: Media[39377] trap invalid opcode ip:56516b163cf8 sp:7f0b35d5afe0 error:0 in chromium[c5d2cf8,565161e30000+e5a3000]
05:07:15 kernel: [drm:__nv_drm_gem_nvkms_mmap [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100] Failed to map NvKmsKapiMemory 0x000000003fd97b48
05:07:15 kernel: traps: Media[364880] trap invalid opcode ip:56516b163cf8 sp:7f0b2bdfbfe0 error:0 in chromium[c5d2cf8,565161e30000+e5a3000]
```

Chromium was running native Wayland at the time (`--ozone-platform=wayland`). See the [NVIDIA forum thread](https://forums.developer.nvidia.com/t/bug-report-wayland-only-dmaallocmapping-gm107-va-mapping-failures-does-not-reproduce-on-x11/353598) and the [GTX 1060 report](https://forums.developer.nvidia.com/t/gtx-1060-580-196-07-chrome-wayland-reels-triggers-nvkms-mapping-failure-and-xid-32-xwayland-works/387610).

## The freeze (December 5, boot -2)

The last lines of the boot, with firewall addresses removed:

```
Dec 05 07:07:21.085417 python[…]: (voice dictation: speech decoded)
Dec 05 07:07:26.182909 python[…]: speech detected -> decoding
Dec 05 07:07:35.666159 kernel: [UFW BLOCK] IN=wlp2s0 … DST=224.0.0.251 … PROTO=2
Dec 05 07:08:06.079235 kernel: [UFW BLOCK] IN=wlp2s0 … DST=224.0.0.1 … PROTO=2
Dec 05 07:08:09.355148 kernel: [UFW BLOCK] IN=wlp2s0 … DST=224.0.0.251 … PROTO=2
-- end of boot --
```

- No i915, NVIDIA (`NVRM`, `Xid`, `nvidia-drm`), lockup, hung-task or machine-check line in the minutes before. The multicast line repeats about every 30–40 seconds; the next one never came, so the machine stopped between 07:08:09 and about 07:08:46.
- The user was active: mpv played around 07:03 (MPRIS lines at 07:03:15), dictation decoded speech at 07:07:21. A video played full screen in the Spotify Chromium app on the HDMI monitor.
- The only non-routine line in the last five minutes: at 07:05:33 the Bluetooth controller timed out on one command and was reset; Bluetooth re-registered its audio endpoints at 07:05:34 and kept working.
- No coredump for that time. `/var/lib/systemd/pstore` empty; pstore backend `none`.
- Settings at the time: `kernel.nmi_watchdog=1`, `kernel.hardlockup_panic=0`, `kernel.softlockup_panic=0`, `kernel.panic=0`.

Next boot (16:48):

```
Dec 05 16:48:39 systemd-journald[530]: File /var/log/journal/<machine-id>/system.journal corrupted or uncleanly shut down, renaming and replacing
Dec 05 16:48:43 systemd-journald[530]: File /var/log/journal/<machine-id>/user-1000.journal corrupted or uncleanly shut down, renaming and replacing
```

## Video decode before and after

Before (Intel render node, which Chromium used for VA-API):

```
$ vainfo --display drm --device /dev/dri/renderD129
vainfo: VA-API version: 1.24 (libva 2.24.0)
vainfo: Driver version: Intel iHD driver for Intel(R) Gen Graphics - 26.3.5 ()
      VAProfileH264Main               :	VAEntrypointVLD
      …
```

After the Intel drivers were removed and `libva-nvidia-driver` installed:

```
$ LIBVA_DRIVER_NAME=nvidia NVD_BACKEND=direct vainfo --display drm --device /dev/dri/renderD128
vainfo: Driver version: VA-API NVDEC driver [direct backend]
      VAProfileH264High               :	VAEntrypointVLD
      VAProfileHEVCMain               :	VAEntrypointVLD
      VAProfileVP9Profile0            :	VAEntrypointVLD

$ vainfo --display drm --device /dev/dri/renderD129      # Intel node, before the reboot
vaInitialize failed with error code -1 (unknown libva error),exit
```

After the reboot the Intel render node no longer exists; `renderD128` is NVIDIA's.

## Login check, before and after the reboot

Test run at 17:48, with i915 still loaded:

```
FAIL: chromium has the Intel GPU open
FAIL: claude-desktop has the Intel GPU open
…
```

First login after the reboot (18:12):

```
== 2026-12-05T18:12:03+01:00 boot …
OK: Intel GPU unused, everything on NVIDIA
```

## Lines present in every boot, including the fixed one

These were checked and are not graphics related:

- `systemd-tpm2-setup: Failed to get or create SRK: State not recoverable` / `Failed to start TPM SRK Setup`.
- `pcieport 0000:00:1c.0: AER: … Physical Layer RxErr` (correctable) on the Wi-Fi card's PCIe port. ASPM was already disabled on every link.
- `ddcutil: Error detecting VCP version … EIO` on one monitor's DDC channel.
