#!/usr/bin/env bash
set -euo pipefail
BR_VERSION="${BR_VERSION:-2025.02.1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$HOME/shortnsweet-build}"
mkdir -p "$WORK"
if [ ! -d "$WORK/buildroot" ]; then
  git clone --depth 1 --branch "$BR_VERSION" https://gitlab.com/buildroot.org/buildroot.git "$WORK/buildroot"
fi
echo "Buildroot listo en $WORK/buildroot"
