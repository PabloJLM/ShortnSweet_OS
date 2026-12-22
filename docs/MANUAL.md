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

Ubuntu/Kubuntu. El proyecto debe vivir en un disco con ext4 (por ejemplo `~/`), porque Buildroot necesita mayusculas/minusculas, permisos y velocidad.

> **Nota: cambio de WSL2 a Kubuntu nativo.** Esta guia se empezo en Ubuntu sobre WSL2 (Windows). Cuando llegue el momento de depurar graficos, QEMU y las SD, me pase a **Kubuntu nativo por comodidad**: sin PATH de Windows con espacios, sin rutas `/mnt/c`, sin `diskpart` ni Etcher en Windows (la SD se graba y se revisa directo desde Linux) y sin desfases de reloj tras suspender. WSL ya no existe en mi equipo, asi que las capturas anteriores al cambio (secciones 1 a 19 y la 20) son de WSL; los comandos son los mismos en Linux nativo. Los problemas propios de WSL estan marcados como *(solo WSL, historico)*.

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

**PATH con espacios** *(solo WSL, historico)*. Mensaje: `Your PATH contains spaces, TABs, and/or newline (\n) characters.` WSL agrega el PATH de Windows (con `Program Files`). Solucion: la linea `export PATH=...` de `build.sh`, que quita las entradas con espacios.

**Clock skew detected** *(solo WSL, historico)*. El reloj de WSL va desfasado (suele pasar tras suspender la laptop). `sudo hwclock -s` y relanzar; Buildroot continua donde quedo.

**Descarga lenta.** `wget` desde savannah.gnu.org puede tardar; Buildroot reintenta y usa espejos.

## 7. Limpieza

`make clean` borra todo lo compilado, incluida la imagen y el toolchain, pero no `dl/` (fuentes). Copiar `sdcard.img` antes. Mientras se aprende conviene no limpiar: Buildroot es incremental.

## 8. Subir al repo

El repo solo tiene texto pequeno. El build vive fuera (`~/shortnsweet-build`).

    git add -A
    git commit -m "Esqueleto inicial BR2_EXTERNAL"
    git push

Estado del repo tras el primer commit (cambios sin preparar y archivos nuevos):

![git status](img/08-git-status.png)

![git commit](img/09-git-commit.png)

Regla: nunca se sube `output/`, `dl/` ni imagenes (`.img`). Cada vez, `git status` antes de `git add -A`.

## 9. Que hay dentro de `output/`

Buildroot compila fuera del arbol de fuentes (`O=`). Recorrer la carpeta ayuda a entender el flujo (manual, cap. 2 y 8):

    cd ~/shortnsweet-build/output
    ls            # build  host  images  staging  target

- `build/`: fuentes descomprimidas y compiladas de cada paquete (`linux-custom`, `busybox-1.37.0`, `host-gcc-final-13.3.0`...).
- `host/`: herramientas para la laptop (compilador cruzado, `mkfs`, etc.).
- `staging/` y `target/`: raiz de compilacion y raiz que acabara en la tarjeta.
- `images/`: resultado final (`Image`, `sdcard.img`, `rootfs.ext4`).

![Arbol de output](img/10-arbol-output.png)

El kernel esta en `build/linux-custom` (el nombre `custom` viene de que se baja un tarball de GitHub, el de Raspberry Pi 6.6.28):

![drivers del kernel](img/11-linux-custom-drivers.png)

## 10. Logo propio de arranque del kernel

El kernel dibuja un logo (el pinguino Tux) al arrancar, uno por cada nucleo del CPU (en la RPi3 salen 4). Para cambiarlo hay que sustituir el archivo `drivers/video/logo/logo_linux_clut224.ppm`.

![Carpeta de logos](img/12-carpeta-logo.png)

Reglas del formato:

- PPM en texto (`P3`), maximo 224 colores, y conviene fondo negro y poco alto (80 px) porque salen 4 copias.
- El `.config` debe tener `Bootup logo` -> `Standard 224-color Linux logo`.

### 10.1 Preparar las imagenes

Dos imagenes de partida (PNG en Descargas de Windows):

![Originales](img/13-imagenes-originales.png)

ImageMagick convierte de PNG a PPM de texto:

    convert /mnt/c/Users/pablo/Downloads/sabrina1.png -resize x80 -colors 200 -compress none ppm:sabrina1.ppm
    head -c 20 sabrina1.ppm

![Conversion 1](img/14-convert-sabrina1.png)

![Vista previa 1](img/15-feh-sabrina1.png)

![Conversion 2](img/16-convert-sabrina2.png)

![Vista previa 2](img/17-feh-sabrina2.png)

La cabecera dice `P3`, ancho y alto, `255`. Se comprueba que el formato es correcto y los colores no pasan de 224:

    for f in sabrina1.ppm sabrina2.ppm; do echo $f; head -c 12 $f | head -2; file $f; done

![Comprobacion](img/18-comprobar-ppm.png)

Los PPM se guardan en el repo en `board/common/logo/` (`sabrina1.ppm`, `sabrina2.ppm`).

Si la imagen tiene transparencia sale con fondo blanco. Solucion al convertir: `-background black -alpha remove -alpha off`, y bajar colores (`-colors 100`) para quedar bajo 224.

### 10.2 Activar el logo en el kernel

Con `scripts/build.sh menuconfig` no, sino con el menu del kernel:

    scripts/build.sh make linux-menuconfig

Ruta: `Device Drivers` -> `Graphics support` -> `Bootup logo` -> marcar `Standard 224-color Linux logo`.

![linux-menuconfig](img/19-linux-menuconfig.png)

![Device Drivers](img/20-device-drivers.png)

![Graphics support](img/21-graphics-support.png)

![Bootup logo](img/22-bootup-logo.png)

Salir guardando. Buildroot muestra `linux custom Updating kernel config with fixups`:

![fixups](img/24-linux-fixups.png)

### 10.3 Copiar el logo con un hook

Editar `external.mk`: un hook se ejecuta antes de compilar el kernel (`LINUX_PRE_BUILD_HOOKS`, manual cap. 18) y copia el PPM elegido sobre el del kernel.

    gedit ~/ShortnSweet/external.mk

    include $(sort $(wildcard $(BR2_EXTERNAL_SHORTNSWEET_PATH)/package/*/*.mk))

    SHORTNSWEET_LOGO ?= sabrina1

    define SHORTNSWEET_LINUX_LOGO
    	cp $(BR2_EXTERNAL_SHORTNSWEET_PATH)/board/common/logo/$(SHORTNSWEET_LOGO).ppm $(@D)/drivers/video/logo/logo_linux_clut224.ppm
    endef
    LINUX_PRE_BUILD_HOOKS += SHORTNSWEET_LINUX_LOGO

La linea de `cp` **debe empezar con TAB**, no con espacios. `?=` permite elegir otro logo desde la linea de comandos: `SHORTNSWEET_LOGO=sabrina2`.

![external.mk](img/23-external-mk.png)

Aplicar:

    scripts/build.sh make linux-rebuild
    scripts/build.sh make

`linux-rebuild` repite la compilacion del kernel sin rehacer el resto. Si hay problemas raros, `linux-dirclean` y reconstruir.

## 11. defconfig propio y `savedefconfig`

`scripts/build.sh rpi3` parte del defconfig `raspberrypi3_64_defconfig` de Buildroot. Para no perder los cambios hechos en `menuconfig` se guardan en un defconfig propio dentro del repo (manual, seccion "Storing the configuration"):

    scripts/build.sh savedefconfig

Esto escribe `~/ShortnSweet/configs/shortnsweet_rpi3_defconfig`. Desde ese momento `build.sh rpi3` usa **ese** archivo y no el base. Hay que revisar que `build.sh` solo cargue el base si el propio no existe, o el siguiente build vuelve a empezar de cero.

Para ver que cambia, comparar con `grep`:

    grep -E "ROOTFS|FIRMWARE|KERNEL" ~/ShortnSweet/configs/shortnsweet_rpi3_defconfig

### 11.1 Tamano del rootfs

Por defecto el rootfs ext4 es muy pequeno (60 MB). Con Mesa y Weston no cabe. En `menuconfig`: `Filesystem images` -> `exact size` = `1G`.

    BR2_TARGET_ROOTFS_EXT2_SIZE="1G"

## 12. Gestionar hardware: fragmento del kernel (DRM/KMS)

Para escritorio hace falta el controlador grafico de la RPi (`vc4`) dentro del kernel. Se busca en `linux-menuconfig` con `/`:

![Buscar](img/25-buscar-drm-vc4.png)

![Resultado](img/26-resultado-drm-vc4.png)

El resultado muestra `DRM_VC4 [=m]`: esta como **modulo**, no compilado en el kernel. Para forzar valores se crea un **fragmento** (archivo con lineas `CONFIG_X=y`; manual, "Configuration of other components" -> `BR2_LINUX_KERNEL_CONFIG_FRAGMENT_FILES`):

    mkdir -p ~/ShortnSweet/board/rpi3
    gedit ~/ShortnSweet/board/rpi3/linux.fragment

    CONFIG_DRM=y
    CONFIG_DRM_VC4=y
    CONFIG_DRM_FBDEV_EMULATION=y

![linux.fragment](img/27-linux-fragment.png)

Registrarlo en `scripts/build.sh menuconfig` -> `Kernel` -> `Additional configuration fragment files`:

![Menu Kernel](img/28-menu-kernel.png)

    $(BR2_EXTERNAL_SHORTNSWEET_PATH)/board/rpi3/linux.fragment

![Ruta del fragmento](img/29-fragment-dialogo.png)

Guardar y verificar con `savedefconfig`:

    scripts/build.sh savedefconfig
    grep FRAGMENT ~/ShortnSweet/configs/shortnsweet_rpi3_defconfig

![Verificacion](img/30-grep-fragment.png)

Importante: despues de cambiar el fragmento hay que rehacer el kernel (`make linux-dirclean && make`), porque el `.config` ya generado no se vuelve a calcular solo.

## 13. Pila grafica: Mesa3D, eudev, Weston y fuentes

Capa por capa (de abajo hacia arriba):

1. **Kernel DRM/KMS + vc4** (seccion 12): maneja la pantalla y la GPU.
2. **eudev**: crea los nodos `/dev/dri/card0` al detectar el hardware.
3. **Mesa3D** con el driver Gallium `vc4`: OpenGL ES/EGL para la GPU.
4. **Weston**: compositor Wayland (el "escritorio").
5. **Fuentes**: Weston necesita al menos una (DejaVu).

### 13.1 Mesa3D

En `menuconfig`, buscar con `/` el simbolo `BR2_PACKAGE_MESA3D` y saltar al resultado con su numero `(1)`:

![Buscar](img/31-buscar-mesa3d.png)

![Resultado](img/32-resultado-mesa3d.png)

Entrar en `mesa3d`, activar `Gallium vc4 driver` y `OpenGL EGL` / `OpenGL ES`:

![Gallium](img/33-mesa3d-gallium.png)

![vc4](img/34-gallium-vc4.png)

### 13.2 eudev (gestion de /dev)

`System configuration` -> `/dev management` -> `Dynamic using devtmpfs + eudev`:

![System configuration](img/35-system-configuration.png)

![/dev management](img/36-dev-management.png)

![eudev](img/37-eudev.png)

### 13.3 Weston

`Target packages` -> `Graphic libraries and applications` -> `weston`. Dejar `DRM compositor` y `desktop shell`. Weston arrastra `libinput`, `seatd` y otras dependencias solo.

![Weston](img/38-weston.png)

### 13.4 Fuentes

`Target packages` -> `Fonts, cursors, icons, sounds and themes` -> `DejaVu fonts`:

![Menu fuentes](img/39-fonts-menu.png)

![DejaVu](img/40-dejavu.png)

### 13.5 Guardar y verificar

    scripts/build.sh savedefconfig
    grep -E "MESA|WESTON|EUDEV|DEJAVU|SEATD|WAYLAND" ~/ShortnSweet/configs/shortnsweet_rpi3_defconfig

Debe aparecer `BR2_PACKAGE_WESTON=y`, `BR2_PACKAGE_MESA3D=y`, `BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_VC4=y`, `BR2_PACKAGE_MESA3D_OPENGL_ES=y`, `BR2_PACKAGE_DEJAVU=y` y `BR2_ROOTFS_DEVICE_CREATION_DYNAMIC_EUDEV=y`.

![Verificacion](img/41-savedefconfig-grafico.png)

Compilar: `scripts/build.sh make`. Es el build mas largo (Mesa, Weston y el toolchain si se reconstruye).

## 14. `config.txt` y `cmdline.txt` propios

La RPi arranca con el firmware de la GPU, que lee `config.txt` y `cmdline.txt` de la particion de arranque. Buildroot los instala desde la configuracion (`BR2_PACKAGE_RPI_FIRMWARE_CONFIG_FILE`, `..._CMDLINE_FILE`). Se hacen propios en el repo.

`board/rpi3/config.txt`:

    start_file=start.elf
    fixup_file=fixup.dat
    kernel=Image
    arm_64bit=1
    dtoverlay=miniuart-bt
    dtoverlay=vc4-kms-v3d
    gpu_mem_1024=100

![config.txt](img/42-config-txt.png)

- `arm_64bit=1` y `kernel=Image`: kernel de 64 bits.
- `dtoverlay=miniuart-bt`: libera el UART bueno para la consola serial.
- `dtoverlay=vc4-kms-v3d`: activa el controlador grafico KMS (sin esto **no hay** `/dev/dri`).

`board/rpi3/cmdline.txt` (**una sola linea**):

    root=/dev/mmcblk0p2 rootwait console=tty1 console=ttyAMA0,115200

![cmdline.txt](img/43-cmdline-txt.png)

- `root=/dev/mmcblk0p2`: particion de la raiz. Si falta o esta mal escrita: `Kernel panic - Unable to mount root fs on unknown-block(0,0)`.
- `console=tty1`: consola en la pantalla; `ttyAMA0`: consola serial.

Despues, en `menuconfig`: `Target packages` -> `Hardware handling` -> `Firmware` -> `rpi-firmware`:

![Firmware](img/44-firmware-menu.png)

![Ruta config.txt](img/45-firmware-config-path.png)

![Rutas](img/46-firmware-paths.png)

    BR2_PACKAGE_RPI_FIRMWARE_CONFIG_FILE="$(BR2_EXTERNAL_SHORTNSWEET_PATH)/board/rpi3/config.txt"
    BR2_PACKAGE_RPI_FIRMWARE_CMDLINE_FILE="$(BR2_EXTERNAL_SHORTNSWEET_PATH)/board/rpi3/cmdline.txt"

Guardar con `savedefconfig` y comprobar:

![savedefconfig](img/47-savedefconfig-firmware.png)

## 15. Grabar la imagen y arrancar

Resultado del build: `~/shortnsweet-build/output/images/sdcard.img`. Se copia a Windows y se graba con **balenaEtcher** o **Raspberry Pi Imager** (`Usar personalizado`):

    cp ~/shortnsweet-build/output/images/sdcard.img /mnt/c/Users/pablo/Downloads/

Boot esperado: logo del kernel (4 copias), mensajes de Linux 6.6.28 aarch64, y el login (`root`, sin contrasena).

Despues de cada build hay que **volver a grabar** la imagen completa, o copiar solo los archivos nuevos a la particion `boot`.

Consejos:

- Siempre apagar con `poweroff` antes de quitar la SD: un apagado sucio corrompe ext4 (`EXT4-fs error ... checksum invalid`).
- `Undervoltage detected!` indica fuente de poca corriente: usar 5V 2.5A.
- Los avisos de WiFi/Bluetooth (`brcmfmac`) son por falta de firmware (`rpi-wifi-firmware`, `rpi-bt-firmware`); no impiden el arranque.

## 16. Errores adicionales y soluciones

**`duplicate filename ... already applied` en `host-gcc-initial`.** Estado roto del toolchain al reconstruir. Solucion: `scripts/build.sh make host-gcc-initial-dirclean` y volver a compilar.

**Mesa: `g++.br_real.br_real: No such file`.** Se reinstalo `host-gcc-final` y el wrapper del compilador quedo mal. Solucion:

    scripts/build.sh make host-gcc-final-dirclean
    rm -f output/host/bin/aarch64-*-g++* output/host/bin/aarch64-*-c++*
    scripts/build.sh make host-gcc-final

Leccion: nunca borrar archivos de un paquete a mano; usar `<paquete>-dirclean` y reconstruir.

**`scripts/build.sh make` no hace nada.** La linea del `case` se pego en la terminal en vez de en el archivo; hay que editar `build.sh` antes de `esac`.

**SD de 32 MB / "writer process ended unexpectedly" (Etcher) / "Error verificando la escritura" (Imager).** Tabla de particiones residual o SD danada o falsa. En Linux nativo se limpia con `lsblk` (identificar la SD) y `sudo wipefs -a /dev/sdX`; en Windows se uso `diskpart` *(historico)* (un comando por linea; revisar que es el disco correcto, el Disco 0 es el de la laptop):

    diskpart
    list disk
    select disk 1
    clean
    create partition primary
    exit

Si sigue igual, cambiar de SD o comprobarla con H2testw / F3.

**Imagen cortada o con recorte en la TV.** Es overscan de la TV (en un monitor se ve completa). Con KMS las opciones `overscan_*` de `config.txt` se ignoran; los margenes se dan en `cmdline.txt` con `video=HDMI-A-1:1280x720@60,margin_left=...`. La TV vieja puede seguir cortando: mejor un monitor.

**Texto muy pequeno.** Bajar la resolucion (`video=HDMI-A-1:1280x720@60`) o usar una fuente de consola mas grande (`CONFIG_FONT_TER16x32` en el kernel y `fbcon=font:TER16x32`).

**No veo lo que escribo.** El prompt queda en la linea inferior fuera del area visible: `clear` (o `Ctrl+L`) lo sube.

## 17. Weston en la RPi

Weston necesita un directorio de runtime:

    mkdir -p /run/user/0
    chmod 700 /run/user/0
    export XDG_RUNTIME_DIR=/run/user/0
    weston --backend=drm

Errores vistos:

- `XDG_RUNTIME_DIR is not set`: falta lo anterior.
- `no drm device found` / `failed to create compositor backend`: `ls /dev/dri` no existe, el kernel no creo el dispositivo DRM. Causas candidatas: `DRM_VC4` quedo como modulo (`=m`) porque el fragmento no se aplico; falta `overlays/vc4-kms-v3d.dtbo` en la SD; `config.txt` de la SD sin `dtoverlay=vc4-kms-v3d`. Diagnostico:

      dmesg | grep -iE "vc4|drm|v3d|firmware" | head -20
      grep -E "^CONFIG_DRM=|^CONFIG_DRM_VC4=|^CONFIG_DRM_FBDEV" ~/shortnsweet-build/output/build/linux-custom/.config
      ls ~/shortnsweet-build/output/images/rpi-firmware/overlays | grep -i vc4-kms
      cat ~/shortnsweet-build/output/images/rpi-firmware/config.txt

  (Este punto sigue **abierto** en la RPi3; en QEMU ya funciona, ver seccion 21.)

## 18. Lecturas de apoyo

Articulo de PQ Angels sobre Embedded Linux (misma secuencia de etapas, generico).

![Articulo](img/07-articulo-pqangels.png)

## 19. Siguientes pasos

1. Llevar a la RPi3 lo que ya funciona en QEMU (seccion 21) y resolver `/dev/dri` ahi.
2. Arranque automatico de Weston y un `weston.ini` con fondo y lanzador.
3. Paquete propio en `package/`.
4. Segunda defconfig para la Orange Pi Zero 3.

## 20. QEMU aarch64: probar la capa grafica sin hardware (ultimo trabajo en WSL)

Para depurar Weston sin esperar a grabar la SD, se arma una segunda configuracion para la maquina virtual `virt` de QEMU. Sirve para comprobar `eudev`, Mesa y Weston en software (`swrast`), sin tocar la RPi. Esta seccion es lo ultimo que se hizo en WSL antes de pasarme a Kubuntu; las capturas son de esa etapa.

### 20.1 Instalar QEMU y partir de la defconfig base

    sudo apt install -y qemu-system-arm

![Instalar QEMU](img/48-qemu-instalar-apt.png)

Se usa un directorio de salida aparte (`output-qemu`) para no mezclarlo con el de la RPi:

    scripts/build.sh make O=~/shortnsweet-build/output-qemu BR2_EXTERNAL=~/ShortnSweet qemu_aarch64_virt_defconfig

![defconfig base](img/49-qemu-defconfig-base.png)

    scripts/build.sh make O=~/shortnsweet-build/output-qemu BR2_EXTERNAL=~/ShortnSweet menuconfig

![menuconfig](img/50-qemu-menuconfig-cmd.png)

![Menu principal](img/51-qemu-menu-principal.png)

### 20.2 eudev para tener `/dev/dri`

`System configuration` -> `/dev management` -> **Dynamic using devtmpfs + eudev**.

![System configuration](img/52-qemu-system-config.png)

![eudev](img/53-qemu-dev-eudev.png)

### 20.3 Mesa3D con renderizado por software

Primero el toolchain necesita C++ (`Toolchain` -> `Enable C++ support`), porque Mesa lo exige:

![C++ antes](img/57-qemu-toolchain-cpp-prev.png)

![C++ activado](img/58-qemu-toolchain-cpp.png)

Luego `Target packages` -> `Graphic libraries and applications`:

![Menu graficas](img/54-qemu-menu-graficas.png)

![Lista](img/55-qemu-graficas-lista.png)

![Weston sin marcar](img/56-qemu-graficas-weston.png)

Marcar `mesa3d`:

![mesa3d](img/59-qemu-mesa3d-marcar.png)

Dentro de mesa3d: **Gallium swrast driver** (render por CPU, no hay GPU en QEMU) y, mas abajo, **OpenGL EGL** y **OpenGL ES**:

![submenu](img/60-qemu-mesa3d-submenu.png)

![swrast](img/61-qemu-mesa3d-swrast.png)

![EGL y ES](img/62-qemu-mesa3d-egl-es.png)

### 20.4 Weston y fuentes

`weston` con el compositor DRM por defecto:

![Weston antes](img/63-qemu-weston-prev.png)

![Weston opciones](img/64-qemu-weston-opciones.png)

Fuentes y cursores (`Fonts, cursors, icons, sounds and themes`): DejaVu y los cursores.

![Menu fuentes](img/65-qemu-fuentes-menu.png)

![DejaVu](img/66-qemu-fuentes-dejavu.png)

### 20.5 Tamano del rootfs

La base de QEMU trae 60 MB de rootfs, insuficiente con Mesa y Weston. Se sube a 1 GB (`Filesystem images` -> `exact size`):

![60M](img/67-qemu-rootfs-60m.png)

![1G](img/68-qemu-rootfs-1g.png)

Verificacion de lo elegido en el `.config`:

    grep -E "WESTON=|MESA3D=|MESA3D_GALLIUM_DRIVER_SWRAST|MESA3D_OPENGL_E|EUDEV=|DEJAVU=|EXT2_SIZE|TOOLCHAIN_BUILDROOT_CXX" ~/shortnsweet-build/output-qemu/.config

![grep](img/69-qemu-grep-verificacion.png)

### 20.6 Compilar y problemas

    scripts/build.sh make O=~/shortnsweet-build/output-qemu BR2_EXTERNAL=~/ShortnSweet 2>&1 | tee -a ~/build-qemu.log

Los avisos `_FORTIFY_SOURCE redefined` (`<command-line>: note: this is the location of the previous definition`) son inofensivos: el build sigue.

![Avisos FORTIFY](img/70-qemu-warnings-fortify.png)

**Suspension del equipo.** Si la laptop se suspende en medio del build, este se interrumpe o el reloj se desfasa. En Windows se ajustaron los tiempos de suspension (captura historica); en Kubuntu conviene desactivar la suspension automatica mientras compila (Preferencias del sistema -> Ahorro de energia) o lanzar el build con `systemd-inhibit --what=sleep make ...`.

![Suspension en Windows](img/71-windows-suspension.png)

**`kmod`: `Error: duplicate filename '0001-fix-O_CLOEXEC.patch'`.** Estado roto del paquete al reanudar. Solucion, sin borrar nada a mano:

    scripts/build.sh make O=~/shortnsweet-build/output-qemu BR2_EXTERNAL=~/ShortnSweet kmod-dirclean

y relanzar el build (misma leccion que en la seccion 16).

![Error kmod](img/72-qemu-error-kmod.png)

### 20.7 Resultado: login por consola serial

El build termino y la imagen arranco en QEMU hasta el prompt de `buildroot login: root` (eudev arranco: `Populating /dev using udev`; red por DHCP `10.0.2.15`).

![Login serial](img/73-qemu-login-serial.png)

Pendiente: arrancar QEMU con ventana grafica, comprobar `/dev/dri` y probar `weston --backend=drm`.

### 20.8 Recuperar la defconfig de QEMU en Kubuntu

Al migrar a Kubuntu, `configs/shortnsweet_qemu_defconfig` y `board/qemu/` (con su `linux.fragment`) **no estaban en el repo** y se perdieron con WSL. Se regeneraron con `savedefconfig` a partir del `.config` que quedo en `output-qemu`, y `board/qemu/linux.fragment` se recreo con lo necesario para el video virtual:

    CONFIG_DRM=y
    CONFIG_DRM_VIRTIO_GPU=y
    CONFIG_DRM_FBDEV_EMULATION=y
    CONFIG_FRAMEBUFFER_CONSOLE=y
    CONFIG_INPUT_EVDEV=y
    CONFIG_VIRTIO_INPUT=y
    CONFIG_USB_HID=y

    scripts/build.sh make O=$HOME/shortnsweet-build/output-qemu BR2_EXTERNAL=$PWD savedefconfig BR2_DEFCONFIG=$PWD/configs/shortnsweet_qemu_defconfig

![savedefconfig](img/74-qemu-savedefconfig.png)

Ademas se quito `BR2_PACKAGE_QT5=y`, que se habia activado sin querer: no se usa y alargaba el build por horas. Se cargo la defconfig y se retomo el build (`shortnsweet_qemu_defconfig`, luego `make` sin objetivo); lo ya compilado se conserva.

![Build final](img/75-qemu-build-final.png)

## 21. Weston funcionando en QEMU

### 21.1 Arrancar la VM: consola en Konsole, pantalla en QEMU

La idea es usar la terminal de Kubuntu como teclado y consola (se puede copiar y pegar) y la ventana de QEMU como pantalla de la VM. `console=ttyAMA0` va **de ultimo** en `-append` para que el login salga por el serial (la terminal), y `-display sdl` evita que la ventana GTK corte la ultima linea:

    cd ~/shortnsweet-build/output-qemu/images
    qemu-system-aarch64 -M virt -cpu cortex-a53 -m 1G -smp 2 -kernel Image \
      -append "rootwait root=/dev/vda console=tty0 console=ttyAMA0" \
      -serial stdio -monitor none \
      -device virtio-gpu-pci,xres=1024,yres=640 -device virtio-keyboard-pci -device virtio-mouse-pci \
      -display sdl -netdev user,id=eth0 -device virtio-net-device,netdev=eth0 \
      -drive file=rootfs.ext4,if=none,format=raw,id=hd0 -device virtio-blk-device,drive=hd0

![Comando de arranque](img/76-qemu-comando-arranque.png)

A la izquierda la terminal (login `root`, sin contrasena) y a la derecha la ventana de QEMU con el log del kernel:

![Login en Konsole](img/77-qemu-login-konsole.png)

Notas: `-monitor none` evita entrar sin querer al monitor de QEMU con `Ctrl+A` y luego `C` (`mon:stdio` lo permite); el aviso `recovery required on readonly filesystem` es ext4 reparandose tras un cierre sucio, usar `poweroff` para evitarlo. Para soltar el raton de la ventana, `Ctrl+Alt+G`.

### 21.2 `/dev/dri`

![/dev/dri](img/81-qemu-dev-dri.png)

    ls /dev/dri            # card0  renderD128
    dmesg | grep -iE "drm|virtio_gpu"

Aparece `virtio_gpu` y `fb0`: el punto abierto de la seccion 17 queda resuelto en QEMU, con eudev, DRM y Mesa.

### 21.3 Weston

    mkdir -p /run/user/0 && chmod 700 /run/user/0 && export XDG_RUNTIME_DIR=/run/user/0 && weston --backend=drm --renderer=pixman

`--renderer=pixman` porque la GPU virtual no tiene aceleracion 3D (`-virgl`): el dibujo va por CPU.

![Log de Weston](img/78-weston-arranque-log.png)

Weston 14.0.1 carga `drm-backend.so`, abre el asiento con libseat y arranca `weston-desktop-shell`. En la ventana de QEMU aparece el escritorio, con la barra superior, el reloj y el icono de terminal:

![Escritorio de Weston](img/79-weston-escritorio.png)

Avisos que no impiden nada (se corrigen despues):

- `could not load cursor 'dnd-move'/'dnd-copy'/'dnd-none'`: falta un tema de cursores completo.
- `xkbcommon: couldn't find a Compose file for locale "C"`: falta la locale; solo desactiva las secuencias compuestas.

![Avisos](img/80-weston-avisos-cursor-xkb.png)

Siguiente: `weston.ini` propio (fondo de Sabrina, lanzador), arranque automatico de Weston y llevarlo a la RPi3.

## Glosario

- Defconfig: opciones que difieren de los valores por defecto.
- Fragmento: archivo con lineas `CONFIG_X=y` que se mezcla con el `.config` del kernel.
- Overlay: archivos copiados al rootfs.
- Hook: funcion que Buildroot ejecuta en un punto del build de un paquete.
- Toolchain: compilador cruzado y libc.
- Device tree: descripcion del hardware para el kernel.
- DRM/KMS: subsistema grafico del kernel.
- Wayland / Weston: protocolo y compositor del escritorio.
- Rootfs: sistema de archivos raiz.
