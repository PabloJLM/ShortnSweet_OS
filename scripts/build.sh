#!/usr/bin/env bash
set -euo pipefail
export PATH="$(printf %s "$PATH" | tr : "\n" | grep -v " " | paste -sd:)"
BOARD="${1:?uso: build.sh rpi3|menuconfig|savedefconfig}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$HOME/shortnsweet-build}"
OUT="$WORK/output"
M=(make -C "$WORK/buildroot" O="$OUT" BR2_EXTERNAL="$ROOT")
case "$BOARD" in
  rpi3)
    if [ -f "$ROOT/configs/shortnsweet_rpi3_defconfig" ]; then
      "${M[@]}" shortnsweet_rpi3_defconfig
    else
      "${M[@]}" raspberrypi3_64_defconfig
    fi
    "${M[@]}" -j"$(nproc)"
    ;;
  menuconfig) "${M[@]}" menuconfig ;;
  savedefconfig) "${M[@]}" savedefconfig BR2_DEFCONFIG="$ROOT/configs/shortnsweet_rpi3_defconfig" ;;
    make) shift; "${M[@]}" "$@" ;;
esac
