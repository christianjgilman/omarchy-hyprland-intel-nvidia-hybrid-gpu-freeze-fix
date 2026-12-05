#!/bin/bash
# install.sh: put an Omarchy laptop with an Intel HD 530 + GTX 1060 on NVIDIA only.
#
# Re-applies everything in README.md ("The fix, layer by layer") after a reinstall or
# an update that undid part of it. Safe to run again: each step checks first and
# skips what is already in place. Every file it replaces or edits is backed up as
# <file>.bak.<unix time>.
#
#   ./install.sh --dry-run     show what would change, change nothing
#   ./install.sh               apply (asks for your sudo password once)
#   ./install.sh --user-only   only the files in your home folder
#   ./install.sh --system-only only /etc, packages and the boot entries
#   ./install.sh --force       skip the hardware check (other Intel + NVIDIA laptops;
#                              read README.md first, the laptop panel goes dark)
#
# Run it as your normal user, not with sudo. Reboot afterwards.

set -euo pipefail

DRY=0 FORCE=0 DO_SYSTEM=1 DO_USER=1
for a in "$@"; do
  case $a in
    -n|--dry-run) DRY=1 ;;
    -f|--force) FORCE=1 ;;
    --user-only) DO_SYSTEM=0 ;;
    --system-only) DO_USER=0 ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
  esac
done

HERE=$(cd "$(dirname "$0")" && pwd)
F=$HERE/files
TAG=omarchy-gpu-freeze-crash-fix
TS=$(date +%s)
CHANGED=0

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
ok()   { printf '  ok      %s\n' "$*"; }
todo() { printf '  %s %s\n' "$( ((DRY)) && echo 'would  ' || echo 'change ')" "$*"; CHANGED=1; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
run()  { ((DRY)) || "$@"; }

[[ $EUID -ne 0 ]] || die "run this as your normal user; it calls sudo itself"

# --- 1. Hardware and system checks -------------------------------------------------
pci_has() { grep -qx "$2" "$1/device" 2>/dev/null && grep -qx "$3" "$1/vendor" 2>/dev/null; }
intel_igpu="" nvidia_pci=""
for d in /sys/bus/pci/devices/*; do
  [[ $(cat "$d/vendor" 2>/dev/null) == 0x8086 && $(cat "$d/class" 2>/dev/null) == 0x030000 ]] && intel_igpu=$(basename "$d")
  [[ $(cat "$d/vendor" 2>/dev/null) == 0x10de && $(cat "$d/class" 2>/dev/null) == 0x030000 ]] && nvidia_pci=$(basename "$d")
done
[[ -n $nvidia_pci ]] || die "no NVIDIA GPU found"
if ((!FORCE)); then
  pci_has "/sys/bus/pci/devices/0000:00:02.0" 0x191b 0x8086 \
    || die "this is not an Intel HD 530 laptop (8086:191b at 00:02.0); read README.md, then use --force"
  pci_has "/sys/bus/pci/devices/$nvidia_pci" 0x1c20 0x10de \
    || die "this is not a GTX 1060 Mobile (10de:1c20); read README.md, then use --force"
fi
[[ -e /usr/share/vulkan/icd.d/nvidia_icd.json ]] || die "the NVIDIA driver is not installed (no nvidia_icd.json)"
command -v limine-update >/dev/null || ((!DO_SYSTEM)) || die "limine-update not found: this script expects Omarchy's Limine + UKI boot"
say "Intel iGPU ${intel_igpu:-none}, NVIDIA GPU $nvidia_pci$( ((DRY)) && echo ', dry run: nothing will change')"

# Files that name the NVIDIA card get this machine's PCI address.
render() { sed "s/0000:01:00\.0/$nvidia_pci/g" "$1"; }

backup() { [[ -e $1 ]] && run "${@:2}" cp -a "$1" "$1.bak.$TS"; return 0; }

# put_file SRC DST MODE [sudo]: install SRC at DST unless DST already matches.
put_file() {
  local src=$1 dst=$2 mode=$3 su=${4:-} tmp
  tmp=$(mktemp); render "$src" >"$tmp"
  if cmp -s "$tmp" "$dst"; then ok "$dst"; rm -f "$tmp"; return 1; fi
  todo "$dst"
  backup "$dst" $su
  run $su install -Dm"$mode" "$tmp" "$dst"
  rm -f "$tmp"; return 0
}

# replace_with FILE TMP: swap in a rebuilt copy of FILE if it differs.
replace_with() {
  local file=$1 tmp=$2
  if [[ -e $file ]] && cmp -s "$tmp" "$file"; then ok "$file"; rm -f "$tmp"; return; fi
  todo "$file"
  ((DRY)) && { diff -u "$file" "$tmp" 2>/dev/null | sed -n '3,$p' | sed 's/^/            /' || true; }
  backup "$file"
  run mkdir -p "$(dirname "$file")"
  if ((DRY)); then rm -f "$tmp"; else mv "$tmp" "$file"; fi
}

# append_block FILE COMMENT SRC: add SRC between markers at the end of FILE.
append_block() {
  local file=$1 c=$2 src=$3
  todo "$file (append NVIDIA-only block)"
  backup "$file"
  ((DRY)) && return
  mkdir -p "$(dirname "$file")"
  { printf '\n%s >>> %s >>>\n' "$c" "$TAG"; render "$src"; printf '%s <<< %s <<<\n' "$c" "$TAG"; } >>"$file"
}

# --- 2. System: kernel ban, initramfs, udev, packages, boot entries --------------------
if ((DO_SYSTEM)); then
  say "System (/etc, packages, boot entries)"
  ((DRY)) || sudo -v
  need_limine=0
  put_file "$F/etc/limine-entry-tool.d/90-freeze-fixes.conf" /etc/limine-entry-tool.d/90-freeze-fixes.conf 644 sudo && need_limine=1
  put_file "$F/etc/modprobe.d/ban-intel-gpu.conf" /etc/modprobe.d/ban-intel-gpu.conf 644 sudo && need_limine=1
  if put_file "$F/etc/udev/rules.d/80-nvidia-pm.rules" /etc/udev/rules.d/80-nvidia-pm.rules 644 sudo; then
    run sudo udevadm control --reload
    run sudo udevadm trigger --subsystem-match=pci --attr-match=vendor=0x10de --action=add
  fi

  # Intel userspace GPU drivers: Vulkan (anv), VA-API (iHD / i965), oneVPL, OpenCL.
  intel_pkgs=()
  for p in vulkan-intel intel-media-driver vpl-gpu-rt libva-intel-driver intel-compute-runtime; do
    pacman -Q "$p" &>/dev/null && intel_pkgs+=("$p")
  done
  if ((${#intel_pkgs[@]})); then
    todo "remove ${intel_pkgs[*]}"
    run sudo pacman -Rns --noconfirm "${intel_pkgs[@]}"
  else
    ok "no Intel Vulkan / VA-API / oneVPL / OpenCL driver installed"
  fi
  if pacman -Q libva-nvidia-driver libva-utils &>/dev/null; then
    ok "libva-nvidia-driver and libva-utils installed"
  else
    todo "install libva-nvidia-driver libva-utils"
    run sudo pacman -S --needed --noconfirm libva-nvidia-driver libva-utils
  fi

  # Lockup capture, live now (the kernel command line covers every later boot).
  want="1 1 10"
  have="$(sysctl -n kernel.hardlockup_panic 2>/dev/null || echo -) $(sysctl -n kernel.softlockup_panic) $(sysctl -n kernel.panic)"
  if [[ $have == "$want" ]]; then ok "sysctl hardlockup_panic=1 softlockup_panic=1 panic=10"
  else todo "sysctl hardlockup_panic=1 softlockup_panic=1 panic=10 (now: $have)"
       run sudo sysctl -q -w kernel.hardlockup_panic=1 kernel.softlockup_panic=1 kernel.panic=10
  fi

  # Rebuild the UKIs if a file changed or one of them lacks the ban.
  ukis_ok=1 can_read=1
  if sudo -n true 2>/dev/null; then
    for u in $(sudo -n sh -c 'ls /boot/EFI/Linux/*.efi 2>/dev/null'); do
      sudo -n objcopy -O binary --only-section=.cmdline "$u" /dev/stdout 2>/dev/null | tr -d '\0' \
        | grep -q 'module_blacklist=i915,xe' || ukis_ok=0
    done
  else
    can_read=0
  fi
  if ((need_limine || (can_read && !ukis_ok))); then
    todo "rebuild boot images (limine-update)"
    run sudo limine-update
  elif ((can_read)); then
    ok "every UKI in /boot/EFI/Linux carries module_blacklist=i915,xe"
  else
    say "  (could not read /boot without a sudo password; run without --dry-run to check the UKIs)"
  fi
fi

# --- 3. User: session environment, Hyprland, apps, login check -----------------------
if ((DO_USER)); then
  say "User ($HOME)"

  env_file=$HOME/.config/uwsm/env-hyprland
  if [[ -e $env_file ]] && { cmp -s <(render "$F/home/.config/uwsm/env-hyprland") "$env_file" || grep -qF ">>> $TAG >>>" "$env_file"; }; then
    ok "$env_file"
  else
    append_block "$env_file" "#" "$F/home/.config/uwsm/env-hyprland"
  fi

  hypr=$HOME/.config/hypr/hyprland.lua
  if [[ ! -e $hypr ]]; then
    say "  skip    $hypr not found (Hyprland before Lua config); the uwsm env file still applies"
  elif grep -qF 'hl.env("NVD_BACKEND", "direct")' "$hypr" && grep -qF 'hl.env("VK_DRIVER_FILES"' "$hypr"; then
    ok "$hypr"
  else
    append_block "$hypr" "--" "$F/home/.config/hypr/nvidia-only.lua"
  fi

  # Chromium (and Chromium apps such as Spotify): X11 via XWayland, no VA-API decode.
  # Replaced lines are kept as "# <tag> was: …" and added ones listed in "# <tag> added: …"
  # (the launcher skips # lines), so uninstall.sh can put the file back exactly.
  cf=$HOME/.config/chromium-flags.conf tmp=$(mktemp) added=()
  if [[ -e $cf ]]; then
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ $line =~ ^--ozone-platform(-hint)?= && $line != --ozone-platform=x11 ]]; then
        printf '# %s was: %s\n' "$TAG" "$line"
      else
        printf '%s\n' "$line"
      fi
    done <"$cf" >"$tmp"
  fi
  for fl in --ozone-platform=x11 --disable-gpu-memory-buffer-video-frames --disable-accelerated-video-decode; do
    grep -qxF -- "$fl" "$tmp" || { echo "$fl" >>"$tmp"; added+=("$fl"); }
  done
  ((${#added[@]})) && printf '# %s added: %s\n' "$TAG" "${added[*]}" >>"$tmp"
  replace_with "$cf" "$tmp"
  [[ -e $cf ]] && grep -qE '^[^#].*(VaapiVideoDecoder|VaapiOnNvidiaGPUs|AcceleratedVideoDecodeLinux)' "$cf" \
    && say "  note    $cf enables a VA-API feature; --disable-accelerated-video-decode still wins"

  # Electron: electron-flags.conf, plus any per-version electronNN-flags.conf, which
  # Arch's launcher reads instead of it when present.
  for ef in "$HOME/.config/electron-flags.conf" "$HOME"/.config/electron[0-9]*-flags.conf; do
    [[ $ef == *electron-flags.conf || -e $ef ]] || continue
    tmp=$(mktemp)
    { [[ -e $ef ]] && cat "$ef" || true; } >"$tmp"
    grep -qxF -- --disable-accelerated-video-decode "$tmp" || echo --disable-accelerated-video-decode >>"$tmp"
    replace_with "$ef" "$tmp"
  done

  mf=$HOME/.config/mpv/mpv.conf
  if [[ -e $mf ]] && grep -qx 'hwdec=nvdec,nvdec-copy' "$mf" && [[ $(grep -c '^[[:space:]]*hwdec=' "$mf") == 1 ]]; then
    ok "$mf"
  else
    tmp=$(mktemp)
    { [[ -e $mf ]] && sed -E "s/^[[:space:]]*(hwdec=.*)$/# $TAG was: \1/" "$mf" || true
      echo "# $TAG: decode on the GTX 1060 (NVDEC) only, never the Intel GPU."
      echo "hwdec=nvdec,nvdec-copy"; } >"$tmp"
    replace_with "$mf" "$tmp"
  fi

  put_file "$F/home/.local/bin/nvidia-only-check" "$HOME/.local/bin/nvidia-only-check" 755 || true
  unit=$HOME/.config/systemd/user/nvidia-only-check.service
  put_file "$F/home/.config/systemd/user/nvidia-only-check.service" "$unit" 644 || true
  if [[ ${OGF_NO_SYSTEMCTL:-0} == 1 ]]; then
    say "  skip    systemctl --user (OGF_NO_SYSTEMCTL=1)"
  elif systemctl --user is-enabled nvidia-only-check.service &>/dev/null; then
    ok "nvidia-only-check.service enabled"
  else
    todo "enable nvidia-only-check.service"
    run systemctl --user daemon-reload
    run systemctl --user enable nvidia-only-check.service
  fi
fi

if ((DRY)); then
  ((CHANGED)) && say "Dry run done: the lines marked 'would' are what a real run changes." \
              || say "Dry run done: everything is already in place."
else
  ((CHANGED)) && say "Done. Reboot, then read ~/.local/state/nvidia-only-check.log (one line per login)." \
              || say "Nothing to do: everything is already in place."
fi
