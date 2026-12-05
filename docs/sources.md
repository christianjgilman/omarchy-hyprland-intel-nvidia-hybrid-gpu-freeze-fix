# Sources

Read on December 5, 2026. Source code links are pinned to the versions installed on the laptop where possible (Chromium 158.0.8127.107, Plymouth 26.134.222, aquamarine 0.15.1, Linux 7.2, Omarchy 4.5.0 / 4.6.0).

## The freeze and the Intel driver

- [omarchy #10350](https://github.com/omacom/omarchy/issues/10350): hybrid Pascal (nvidia-580xx) + Intel iGPU, Hyprland crashes when the NVIDIA-driven monitors are in use, i915 `rcs0` GPU hang; NVIDIA-first `AQ_DRM_DEVICES` fixes it. Filed from this laptop.
- [omarchy #17097](https://github.com/omacom/omarchy/issues/17097): Alienware 15 R2 with the same i7-6700HQ, HD 530, driver and kernel; hard freeze with nothing logged; `i915.enable_dc=0` fixes it.
- [drm/i915 #17948](https://gitlab.freedesktop.org/drm/i915/kernel/-/issues/17948): "The journal ends mid-stream; there is no panic, Oops, NMI/hardlockup or vmcore."
- [torvalds/linux 656d1b89e5ff](https://github.com/torvalds/linux/commit/656d1b89e5ffb83036ab0e2a24be7558f34365c7): Skylake watermark fix; with two external monitors "eventually the entire system will just freeze".
- [Linux: lockup watchdogs](https://docs.kernel.org/admin-guide/lockup-watchdogs.html): by default a detected lockup means "the system will stay locked up"; `nmi_watchdog=panic`, `softlockup_panic`, `panic=`.
- [Linux: kernel parameters](https://docs.kernel.org/admin-guide/kernel-parameters.html): `module_blacklist=`, `panic=`, `nmi_watchdog=`.
- [Omarchy initramfs hooks (v4.6.0)](https://github.com/omacom/omarchy/blob/v4.6.0/etc/mkinitcpio.conf.d/omarchy_hooks.conf): hybrids load the iGPU driver early "for early KMS at the LUKS prompt".
- [Arch wiki: Intel graphics](https://wiki.archlinux.org/title/Intel_graphics): `enable_dc`, `enable_psr`, `enable_fbc`.

## Banning the Intel GPU

- [Arch wiki: Kernel module, blacklisting](https://wiki.archlinux.org/title/Kernel_module#Blacklisting): `module_blacklist=` makes the kernel "completely refuse to load the module"; `install <module> /bin/false`.
- [Linux commit 2e8c90386db4](https://github.com/torvalds/linux/commit/2e8c90386db48e425997ca644fa40876b2058b30) and [sound/hda/core/i915.c](https://github.com/torvalds/linux/blob/v7.2/sound/hda/core/i915.c#L15-L18): `snd_hda_core.gpu_bind`; HD audio waits for i915 on Skylake unless it is `0`.
- [sound/hda/controllers/intel.c](https://github.com/torvalds/linux/blob/v7.2/sound/hda/controllers/intel.c#L2207-L2229): the Skylake HDA probe path that waits for the display driver.
- [Plymouth ply-device-manager.c (26.134.222)](https://gitlab.freedesktop.org/plymouth/plymouth/-/blob/26.134.222/src/libply-splash-core/ply-device-manager.c#L343-L358): simpledrm is skipped unless `plymouth.use-simpledrm` is set.
- [Fedora: PlymouthUseSimpledrm](https://fedoraproject.org/wiki/Changes/PlymouthUseSimpledrm).
- [Arch wiki: Kernel mode setting](https://wiki.archlinux.org/title/Kernel_mode_setting#Configuration) and [simpledrm.c](https://github.com/torvalds/linux/blob/v7.2/drivers/gpu/drm/sysfb/simpledrm.c#L839-L855): the firmware framebuffer keeps the boot mode when no GPU driver takes over.
- [acpi_video.c](https://github.com/torvalds/linux/blob/v7.2/drivers/acpi/acpi_video.c#L2119-L2226): no backlight device without the native driver.
- [omarchy #21304](https://github.com/omacom/omarchy/issues/21304): DPMS "only paints black on simpledrm".
- [intel_rc6.c](https://github.com/torvalds/linux/blob/v7.2/drivers/gpu/drm/i915/gt/intel_rc6.c): RC6 idle power state is run by i915.
- [Arch wiki: Limine](https://wiki.archlinux.org/title/Limine): `limine-entry-tool`, drop-ins, `limine-update`.

## Pinning Hyprland, OpenGL, Vulkan and VA-API to NVIDIA

- [aquamarine DRM.cpp (v0.15.1)](https://github.com/hyprwm/aquamarine/blob/v0.15.1/src/backend/drm/DRM.cpp#L121-L260): opens every DRM card unless `AQ_DRM_DEVICES` pins it.
- [Hyprland wiki: multi-GPU](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/extra/multi-gpu.md) and [environment variables](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/environment-variables.md).
- [omarchy #8776](https://github.com/omacom/omarchy/issues/8776): a `/dev/dri/by-path/…` name in `AQ_DRM_DEVICES` silently loops the login (the colons in it are the list separator).
- [Omarchy default/hypr/nvidia.lua (v4.5.0)](https://github.com/omacom/omarchy/blob/v4.5.0/default/hypr/nvidia.lua): sets `NVD_BACKEND=egl` on Pascal.
- [Vulkan loader: environment variables](https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderInterfaceArchitecture.md#table-of-debug-environment-variables): `VK_DRIVER_FILES` replaces `VK_ICD_FILENAMES`.
- [nvidia-vaapi-driver](https://github.com/elFarto/nvidia-vaapi-driver), [README: upstream regressions](https://github.com/elFarto/nvidia-vaapi-driver#upstream-regressions) ("The EGL backend is broken on driver versions 525 or later"), [v0.0.18 release](https://github.com/elFarto/nvidia-vaapi-driver/releases/tag/v0.0.18), [Arch package](https://archlinux.org/packages/extra/x86_64/libva-nvidia-driver/).
- [Arch wiki: Hardware video acceleration](https://wiki.archlinux.org/title/Hardware_video_acceleration#NVIDIA_driver_only): NVDEC codec support by generation (AV1 needs Ampere+).

## Chromium, Electron and mpv

- [media_switches.cc (158.0.8127.107)](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/media/base/media_switches.cc): `AcceleratedVideoDecoder` is `FEATURE_ENABLED_BY_DEFAULT`; `VaapiOnNvidiaGPUs` is off because NVIDIA VA-API drivers "can sometimes cause crashes" (crbug 1492880).
- [vaapi_wrapper.cc (158.0.8127.107)](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/media/gpu/vaapi/vaapi_wrapper.cc): skips NVIDIA devices, so VA-API lands on the Intel node.
- [gpu_main.cc (158.0.8127.107)](https://chromium.googlesource.com/chromium/src/+/refs/tags/158.0.8127.107/content/gpu/gpu_main.cc): `--disable-accelerated-video-decode` keeps VA-API from starting.
- [Chromium VA-API doc](https://chromium.googlesource.com/chromium/src/+/main/docs/gpu/vaapi.md).
- [nvidia-vaapi-driver #474](https://github.com/elFarto/nvidia-vaapi-driver/issues/474): Chromium GPU process aborts on short videos (0.0.18, Hyprland 0.56.2).
- [nvidia-vaapi-driver #486](https://github.com/elFarto/nvidia-vaapi-driver/issues/486): black video on driver 580.178.04.
- [NVIDIA bug 5762513 thread](https://forums.developer.nvidia.com/t/bug-report-wayland-only-dmaallocmapping-gm107-va-mapping-failures-does-not-reproduce-on-x11/353598): `Failed to map NvKmsKapiMemory` with Chromium on native Wayland; does not reproduce on X11.
- [GTX 1060 + 580 + Chrome Wayland report](https://forums.developer.nvidia.com/t/gtx-1060-580-196-07-chrome-wayland-reels-triggers-nvkms-mapping-failure-and-xid-32-xwayland-works/387610): `--ozone-platform=x11` fixes it; `--disable-accelerated-video-decode` alone did not.
- [NVIDIA 580 README: Wayland known issues](https://download.nvidia.com/XFree86/Linux-x86_64/580.95.05/README/wayland-issues.html).
- [Arch wiki: Chromium on XWayland](https://wiki.archlinux.org/title/Chromium#Running_on_Xwayland) and [hardware video acceleration](https://wiki.archlinux.org/title/Chromium#Hardware_video_acceleration).
- [Arch wiki: Electron configuration files](https://wiki.archlinux.org/title/Electron#Configuration_files) and [Electron command-line switches](https://www.electronjs.org/docs/latest/api/command-line-switches).
- [mpv manual: --hwdec](https://mpv.io/manual/stable/#options-hwdec): nvdec is "the newest, and recommended method"; [Arch wiki: mpv](https://wiki.archlinux.org/title/Mpv#Hardware_video_acceleration).

## NVIDIA power management

- [NVIDIA 580 README: dynamic power management](https://download.nvidia.com/XFree86/Linux-x86_64/580.95.05/README/dynamicpowermanagement.html): runtime D3 is for Turing and newer, not Pascal.
- [omarchy #3242](https://github.com/omacom/omarchy/issues/3242): random hard freezes on an Intel + GTX 1060 laptop tied to NVIDIA runtime power management.
- [udev(7)](https://www.freedesktop.org/software/systemd/man/latest/udev.html): `ATTR{power/control}` assignment.

## Omarchy updates

- [omarchy-update (v4.5.0)](https://github.com/omacom/omarchy/blob/v4.5.0/bin/omarchy-update): runs only pending migrations.
- [Migration 1784401744](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1784401744.sh) and [1793452544](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1793452544.sh): add Intel video packages; already run on this laptop.
- [Migration 1795834060](https://github.com/omacom/omarchy/blob/v4.6.0/migrations/1795834060.sh) and [splash session (v4.6.0)](https://github.com/omacom/omarchy/blob/v4.6.0/default/splash/session#L1-L90): Omarchy 4.6.0 replaces Plymouth with its own splash.
- [Omarchy install/hardware/nvidia.sh (v4.6.0)](https://github.com/omacom/omarchy/blob/v4.6.0/install/hardware/nvidia.sh) and [intel/video-acceleration.sh](https://github.com/omacom/omarchy/blob/v4.6.0/install/hardware/intel/video-acceleration.sh): what a fresh install puts on a hybrid laptop.
