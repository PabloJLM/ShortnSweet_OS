# Short n' Sweet

Distro minima basada en Buildroot con arbol externo (BR2_EXTERNAL).

## Requisitos (Ubuntu/Kubuntu, disco ext4)

El proyecto se desarrollo primero en WSL2 y luego se paso a Kubuntu nativo por comodidad; ver `docs/MANUAL.md`.

    sudo apt install build-essential git wget cpio unzip rsync bc file libncurses-dev libssl-dev python3

## Uso

    scripts/setup.sh
    scripts/build.sh rpi3
    scripts/build.sh menuconfig
    scripts/build.sh savedefconfig

La imagen queda en `~/shortnsweet-build/output/images/sdcard.img`.

## Estructura

- `configs/`: defconfigs por placa
- `board/common/overlay/`: archivos copiados al rootfs
- `board/<placa>/`: scripts, extlinux, device trees
- `package/`: paquetes propios
