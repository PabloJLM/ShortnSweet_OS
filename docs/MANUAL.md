# Manual de Short n' Sweet: construir una distro con Buildroot desde cero

Idea del proyecto: hacer algo como Hannah Montana Linux, la distro temática basada en la serie, pero con Sabrina Carpenter como inspiración (el nombre viene de su álbum Short n' Sweet). La personalización visual y de ambiente (fondos, motd, tema, sonidos) se hará sobre la base técnica que arma este manual.

Objetivo técnico: generar una imagen de Linux para la Raspberry Pi 3 Model B v1.2 en 64 bits (aarch64), con un repo propio que luego se reutiliza para la Orange Pi Zero 3.

Referencia: manual oficial de Buildroot. Capitulos 2 (requisitos), 3 (obtener Buildroot), 4 (quick start) y 9 (arboles externos, BR2_EXTERNAL).

![Manual de Buildroot](img/00-manual-buildroot.png)

## 0. Conceptos

Esto se llama desarrollo de Linux embebido con compilacion cruzada: en una laptop x86 se compila un sistema para otra arquitectura. Buildroot automatiza las etapas:

1. Toolchain: compilador cruzado, binutils y libc.
2. Bootloader: primer codigo que corre y carga el kernel.
3. Kernel de Linux y device tree (descripcion del hardware).
4. Rootfs: sistema de archivos raiz con busybox y paquetes.
5. Imagen (`sdcard.img`) lista para grabar en la SD.

Buildroot se mantiene separado de tu trabajo. Tu trabajo vive en un arbol externo (BR2_EXTERNAL): una carpeta propia con configs, overlays y paquetes.

## 1. Preparar el entorno

Ubuntu en WSL2. El proyecto debe vivir en el disco de Linux (`~/`), no en `/mnt/c`, porque Buildroot necesita ext4 (mayusculas/minusculas, permisos y velocidad).

Dependencias (manual, cap. 2):

    sudo apt update
    sudo apt install -y build-essential git wget cpio unzip rsync bc file libncurses-dev libssl-dev python3

![Dependencias](img/01-apt-dependencias.png)

## 2. Crear el repo (arbol externo)

El manual (cap. 9) pide como minimo tres archivos en la raiz del arbol: `external.desc`, `external.mk` y `Config.in`. El resto es la estructura que usamos.

    mkdir -p ~/ShortnSweet && cd ~/ShortnSweet
    git init
    mkdir -p configs package scripts board/common/overlay/etc board/rpi3 board/orangepi_zero3

Archivos obligatorios:

    printf "name: SHORTNSWEET\ndesc: Short n' Sweet\n" > external.desc
    printf 'include $(sort $(wildcard $(BR2_EXTERNAL_SHORTNSWEET_PATH)/package/*/*.mk))\n' > external.mk
    touch Config.in

- `external.desc`: nombre del arbol. Solo mayusculas, numeros y `_`. Con el, Buildroot define `BR2_EXTERNAL_SHORTNSWEET_PATH`, la ruta absoluta de tu repo.
- `external.mk`: se incluye siempre; aqui carga los `.mk` de tus paquetes.
- `Config.in`: menu de opciones de tus paquetes; vacio por ahora.

Archivos propios:

- `configs/`: defconfigs por placa (una defconfig es la lista de opciones que difieren de los valores por defecto).
- `board/common/overlay/`: archivos que se copian tal cual al rootfs.
- `board/rpi3/`, `board/orangepi_zero3/`: archivos especificos de cada placa.
- `package/`: paquetes propios.

Un mensaje de bienvenida para comprobar luego el overlay:

    printf "Short n' Sweet\nKernel \\r en \\l\n" > board/common/overlay/etc/motd

## 3. Obtener Buildroot (cap. 3)

Buildroot no va dentro del repo; se clona aparte. Archivo `scripts/setup.sh`:

    cat > scripts/setup.sh <<'SCRIPT'
    #!/usr/bin/env bash
    set -euo pipefail
    BR_VERSION="${BR_VERSION:-2025.02.1}"
    WORK="${WORK:-$HOME/shortnsweet-build}"
    mkdir -p "$WORK"
    if [ ! -d "$WORK/buildroot" ]; then
      git clone --depth 1 --branch "$BR_VERSION" https://gitlab.com/buildroot.org/buildroot.git "$WORK/buildroot"
    fi
    echo "Buildroot listo en $WORK/buildroot"
    SCRIPT
    chmod +x scripts/setup.sh
    scripts/setup.sh

![Clonando](img/02-setup-clonando.png)

El aviso de detached HEAD es normal: se clono una etiqueta, no una rama.

![Buildroot listo](img/03-setup-listo.png)

Nota de version: el manual que se usa es el 2026.11 y la etiqueta de arriba es 2025.02.1. Conviene fijar `BR_VERSION` a una etiqueta de la serie del manual cuando se migre.

## 4. Script de build (cap. 4)

Buildroot se usa con `make`. Se separa la salida con `O=` y se enlaza el arbol externo con `BR2_EXTERNAL=` (cap. 9). Archivo `scripts/build.sh`:

    cat > scripts/build.sh <<'SCRIPT'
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
    esac
    SCRIPT
    chmod +x scripts/build.sh

Que hace:
- `raspberrypi3_64_defconfig` es la configuracion oficial de Buildroot para la RPi3 en 64 bits; se usa de base la primera vez.
- Cuando exista tu `shortnsweet_rpi3_defconfig`, se usa esa.
- La linea de `export PATH` se explica en la seccion de errores.

## 5. Primer build

    scripts/build.sh rpi3 2>&1 | tee ~/build-rpi3.log

![Inicio](img/04-build-inicio.png)

Fases que se ven en el log: herramientas del host (por ejemplo `host-e2fsprogs`, que arma sistemas de archivos), descarga de fuentes (`>>> host-attr 2.5.2 Downloading`), toolchain, kernel, rootfs e imagen.

![host-e2fsprogs](img/05-build-e2fsprogs.png)

![Descarga](img/06-build-descarga-attr.png)

Tamano y tiempo estimados: descargas 1 a 2 GB, 8 a 12 GB de disco, imagen de 150 a 300 MB, de 40 min a 2 h el primer build.

## 6. Errores encontrados

**PATH con espacios.** Mensaje: `Your PATH contains spaces, TABs, and/or newline (\n) characters.` WSL agrega el PATH de Windows (con `Program Files`). Solucion: la linea `export PATH=...` de `build.sh`, que quita las entradas con espacios.

**Clock skew detected.** El reloj de WSL va desfasado (suele pasar tras suspender la laptop). `sudo hwclock -s` y relanzar; Buildroot continua donde quedo.

**Descarga lenta.** `wget` desde savannah.gnu.org puede tardar; Buildroot reintenta y usa espejos.

## 7. Limpieza

`make clean` borra todo lo compilado, incluida la imagen y el toolchain, pero no `dl/` (fuentes). Copiar `sdcard.img` antes. Mientras se aprende conviene no limpiar: Buildroot es incremental.

## 8. Subir al repo

El repo solo tiene texto pequeno. El build vive fuera (`~/shortnsweet-build`).

    git add -A
    git commit -m "Esqueleto inicial BR2_EXTERNAL"
    git push

## 9. Lecturas de apoyo

Articulo de PQ Angels sobre Embedded Linux (misma secuencia de etapas, generico).

![Articulo](img/07-articulo-pqangels.png)

## 10. Siguientes pasos

1. Grabar `sdcard.img` y arrancar la RPi3 por serial o HDMI.
2. Personalizar con overlay, `menuconfig` y `savedefconfig`.
3. Paquete propio en `package/`.
4. Kernel propio y device tree.
5. Segunda defconfig para la Orange Pi Zero 3.

## Glosario

- Defconfig: opciones que difieren de los valores por defecto.
- Overlay: archivos copiados al rootfs.
- Toolchain: compilador cruzado y libc.
- Device tree: descripcion del hardware para el kernel.
- Rootfs: sistema de archivos raiz.
