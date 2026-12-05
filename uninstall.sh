#!/bin/bash
# uninstall.sh: undo install.sh and give the Intel HD 530 back to the system.
#
#   ./uninstall.sh --dry-run   show what would change, change nothing
#   ./uninstall.sh             undo everything (asks for your sudo password once)
#   ./uninstall.sh --user-only / --system-only
#
# It removes the kernel ban, the udev rule and the login check, takes the NVIDIA-only
# blocks out of your config files, reinstalls Omarchy's Intel drivers (vulkan-intel,
# intel-media-driver, vpl-gpu-rt) and rebuilds the boot images. Every file it edits
# is backed up as <file>.bak.<unix time>. Reboot afterwards.

set -euo pipefail

DRY=0 DO_SYSTEM=1 DO_USER=1
for a in "$@"; do
  case $a in
    -n|--dry-run) DRY=1 ;;
    --user-only) DO_SYSTEM=0 ;;
    --system-only) DO_USER=0 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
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
run()  { ((DRY)) || "$@"; }
[[ $EUID -ne 0 ]] || { echo "run this as your normal user; it calls sudo itself" >&2; exit 1; }

# rewrite FILE TMP: swap in TMP (FILE with our lines taken out) if it differs.
rewrite() {
  local file=$1 tmp=$2
  if cmp -s "$tmp" "$file"; then ok "$file"; rm -f "$tmp"; return; fi
  todo "$file"
  ((DRY)) && { diff -u "$file" "$tmp" | sed -n '3,$p' | sed 's/^/            /' || true; rm -f "$tmp"; return; }
  cp -a "$file" "$file.bak.$TS"
  if [[ -s $tmp ]]; then cat "$tmp" >"$file"; else rm -f "$file"; fi
  rm -f "$tmp"
}

# strip_block FILE: drop the marked block, and the unmarked block a hand install left
# in hyprland.lua (from "-- NVIDIA ONLY (2026-12-05)" to the VK_ICD_FILENAMES line).
strip_block() {
  local file=$1 tmp
  [[ -e $file ]] || { ok "$file (not there)"; return; }
  tmp=$(mktemp)
  awk -v tag="$TAG" '
    index($0, ">>> " tag " >>>") { skip = 1; next }
    index($0, "<<< " tag " <<<") { skip = 0; next }
    /^-- NVIDIA ONLY \(2026-12-05\)/ { legacy = 1 }
    legacy { if ($0 ~ /hl\.env\("VK_ICD_FILENAMES"/) legacy = 0; next }
    !skip' "$file" >"$tmp"
  # drop the blank line install.sh put before the block
  sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp"
  rewrite "$file" "$tmp"
}

if ((DO_SYSTEM)); then
  say "System (/etc, packages, boot entries)"
  ((DRY)) || sudo -v
  for f in /etc/limine-entry-tool.d/90-freeze-fixes.conf /etc/modprobe.d/ban-intel-gpu.conf /etc/udev/rules.d/80-nvidia-pm.rules; do
    if [[ -e $f ]]; then todo "remove $f"; run sudo mv "$f" "/root/$(basename "$f").removed.$TS"
    else ok "$f (not there)"; fi
  done
  ((DRY)) || sudo udevadm control --reload
  have="$(sysctl -n kernel.hardlockup_panic 2>/dev/null || echo 0) $(sysctl -n kernel.softlockup_panic) $(sysctl -n kernel.panic)"
  if [[ $have != "0 0 0" ]]; then
    todo "sysctl hardlockup_panic=0 softlockup_panic=0 panic=0 (now: $have)"
    run sudo sysctl -q -w kernel.hardlockup_panic=0 kernel.softlockup_panic=0 kernel.panic=0
  fi
  missing=()
  for p in vulkan-intel intel-media-driver vpl-gpu-rt; do pacman -Q "$p" &>/dev/null || missing+=("$p"); done
  if ((${#missing[@]})); then todo "install ${missing[*]}"; run sudo pacman -S --needed --noconfirm "${missing[@]}"
  else ok "Intel drivers installed"; fi
  todo "rebuild boot images (limine-update)"
  run sudo limine-update
fi

if ((DO_USER)); then
  say "User ($HOME)"
  env_file=$HOME/.config/uwsm/env-hyprland
  if [[ -e $env_file ]] && cmp -s "$F/home/.config/uwsm/env-hyprland" "$env_file"; then
    todo "remove $env_file (it holds only the NVIDIA-only settings)"
    run mv "$env_file" "$env_file.bak.$TS"
  else
    strip_block "$env_file"
  fi
  strip_block "$HOME/.config/hypr/hyprland.lua"

  # Chromium: take out the lines install.sh added (listed in "# <tag> added: …"; for a
  # hand install, the two NVIDIA-only flags) and put back the lines it replaced. With no
  # --ozone-platform line left, use Omarchy's default ones.
  cf=$HOME/.config/chromium-flags.conf
  if [[ -e $cf ]]; then
    tmp=$(mktemp)
    if grep -q "^# $TAG added: " "$cf"; then
      remove=$(sed -n "s/^# $TAG added: //p" "$cf" | tr ' ' '\n')
    else
      remove=$'--ozone-platform=x11\n--disable-accelerated-video-decode'
    fi
    { grep -vxF -f <(printf '%s\n' "$remove") "$cf" | grep -v "^# $TAG added: " | sed "s/^# $TAG was: //"; } >"$tmp" || true
    omarchy_default=/usr/share/omarchy/config/chromium-flags.conf
    if ! grep -q '^--ozone-platform=' "$tmp" && [[ -e $omarchy_default ]]; then
      { grep -E '^--ozone-platform(-hint)?=' "$omarchy_default" || true; cat "$tmp"; } >"$tmp.2"
      mv "$tmp.2" "$tmp"
    fi
    rewrite "$cf" "$tmp"
  fi
  for ef in "$HOME/.config/electron-flags.conf" "$HOME"/.config/electron[0-9]*-flags.conf; do
    [[ -e $ef ]] || continue
    tmp=$(mktemp); grep -vxF -- '--disable-accelerated-video-decode' "$ef" >"$tmp" || true; rewrite "$ef" "$tmp"
  done
  mf=$HOME/.config/mpv/mpv.conf
  if [[ -e $mf ]]; then
    tmp=$(mktemp)
    { grep -vE "^hwdec=nvdec,nvdec-copy$|^# $TAG:|^# Decode video on the GTX 1060|^# nvdec = zero-copy" "$mf" \
        | sed "s/^# $TAG was: //"; } >"$tmp" || true
    rewrite "$mf" "$tmp"
  fi

  unit=$HOME/.config/systemd/user/nvidia-only-check.service
  if [[ -e $unit ]]; then
    todo "disable and remove nvidia-only-check.service"
    [[ ${OGF_NO_SYSTEMCTL:-0} == 1 ]] || run systemctl --user disable nvidia-only-check.service
    run rm -f "$unit"
  fi
  if [[ -e $HOME/.local/bin/nvidia-only-check ]]; then
    todo "remove ~/.local/bin/nvidia-only-check"; run rm -f "$HOME/.local/bin/nvidia-only-check"
  fi
fi

if ((DRY)); then say "Dry run done: the lines marked 'would' are what a real run changes."
elif ((CHANGED)); then say "Done. Reboot to bring the Intel GPU back."
else say "Nothing to undo."; fi
