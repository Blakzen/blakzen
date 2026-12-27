# Blakzen OS — planteamiento

> El proyecto empezó llamándose Atlas; se renombró a Orbe el 8 dic 2026 porque ya existe una distro "Atlas Linux", y a Blakzen el 10 dic 2026: el nombre transmite la calma que es uno de sus principios, y el dominio blakzen.com ya era nuestro. Los comandos usan el prefijo `bzn-` (libre en Arch y AUR); paquetes y carpetas, el nombre completo.

## La idea en una frase

Un Linux con base mínima y siempre actualizada, y un escritorio propio donde **todo** (arranque, login, shell, apps, ajustes) habla el mismo lenguaje visual.

## Por qué Linux se ve feo (y qué atacamos)

El problema no es que falten escritorios, es la **inconsistencia**: dos toolkits (GTK y Qt) que no se parecen, iconos de tres familias distintas, tipografías mal configuradas, un arranque con texto parpadeando, un login que no pega con el escritorio y diálogos de cada padre y madre. El proyecto gana o pierde en esa coherencia, no en escribir un gestor de ventanas.

## Decisiones clave

| Capa | Elección | Por qué | Alternativa |
|---|---|---|---|
| Base | **Arch Linux** (perfil `archiso` propio) | Rolling: kernel, Mesa y Wayland siempre al día. Base en modo texto ~120–150 MB de RAM. `archiso` genera una ISO propia desde un directorio versionable. glibc = compatibilidad total (Steam, Nvidia, Electron). | Void Linux (runit, aún más ligera, menos paquetes). Alpine queda descartada para escritorio: musl rompe software propietario. |
| Sesión gráfica | **Wayland** únicamente | X11 está en mantenimiento; todo lo nuevo (HDR, escalado fraccional, VRR) va por Wayland. | — |
| Compositor (fase 1) | **Hyprland** | Ya trae blur, esquinas redondeadas, animaciones y tiling. Permite centrarse en el diseño. | niri, labwc |
| Shell del escritorio | **Quickshell** (QML) | Barra, dock, lanzador, notificaciones y panel rápido se escriben como componentes declarativos, con animaciones en GPU. Es donde vive el 90 % de la identidad visual. | Astal/AGS (GTK + TypeScript) |
| Login | **greetd** + greeter propio en Quickshell | El login usa los mismos componentes que el escritorio. | — |
| Arranque | **Plymouth** con tema propio + arranque silencioso | Del firmware al login sin una sola línea de texto. | — |
| Compositor (fase futura) | Propio, sobre **Smithay** (Rust) | Solo si Hyprland limita el diseño. Es el camino que siguió COSMIC. | wlroots (C) |

**Lo que NO hacemos:** Linux From Scratch (meses de trabajo sin nada visible y un sistema imposible de mantener solo), ni un compositor propio antes de tener el diseño validado.

## Arquitectura

```
┌────────────────────────────────────────────────┐
│ Apps (GTK4/libadwaita y Qt6, tematizadas)      │
├────────────────────────────────────────────────┤
│ Shell Blakzen: barra · dock · lanzador ·         │
│ notificaciones · panel rápido · login          │  ← Quickshell (QML)
├────────────────────────────────────────────────┤
│ Compositor Wayland (Hyprland → propio)         │
├────────────────────────────────────────────────┤
│ PipeWire · NetworkManager · greetd · Plymouth  │
├────────────────────────────────────────────────┤
│ Arch base: kernel · systemd · pacman           │
└────────────────────────────────────────────────┘
```

## Principios de diseño

1. **Una sola voz.** Una tipografía de interfaz, una monoespaciada, una familia de iconos de trazo fino, un color de acento.
2. **El contenido manda.** Ventanas sin barras de título pesadas; el cromo es una línea de 1 px.
3. **Teclado primero.** Todo se alcanza desde el lanzador. El ratón es opcional.
4. **Calma.** Fondo casi negro, mucho aire, animaciones de 150–200 ms. Nada de neón ni de efectos porque sí.
5. **Sin configuración obligatoria.** Sale bonito de fábrica; los ajustes son pocos y están en un solo sitio.

## Objetivos medibles

- Modo texto tras el arranque: **< 150 MB** de RAM.
- Escritorio completo en reposo: **< 500 MB** de RAM.
- Del gestor de arranque al login: **< 5 s** en SSD.
- ISO instalable: **< 1,5 GB**.

## Fases

**Fase 0 — Base reproducible.** Perfil `archiso` en este repositorio, script que construye la ISO y la arranca en QEMU hasta una TTY. Medir RAM y tiempo de arranque.
*Hecho cuando:* un comando genera la ISO y arranca en la máquina virtual.

**Fase 1 — Escritorio mínimo.** greetd → Hyprland → shell en Quickshell con barra, lanzador y dock, siguiendo el mock.
*Hecho cuando:* se puede iniciar sesión, abrir un terminal y un navegador sin tocar una TTY.

**Fase 2 — Identidad.** Tema GTK y Qt, iconos, cursor, tipografías, fondo, Plymouth, login, notificaciones y panel rápido.
*Hecho cuando:* no queda ninguna pantalla, del arranque al apagado, con el aspecto por defecto de otro proyecto.

**Fase 3 — Sistema completo.** Instalador gráfico (propio, en el shell; hecho), aplicación de ajustes (primera versión hecha), selección de apps por defecto.
*Hecho cuando:* alguien que no eres tú lo instala en un portátil real sin ayuda.

**Fase 4 — Distribución.** Repositorio de paquetes propio, ISOs publicadas, web. Valorar actualizaciones atómicas con vuelta atrás (instantáneas Btrfs).

## Ruta tras la primera instalación real (9 dic 2026)

Blakzen se instaló y funcionó en un portátil real. De esa prueba y de lo pendiente sale esta ruta:

**Etapa 1 — Lo que se vio en el portátil**
1. Sistema en vivo: al entrar, una bienvenida con «Probar Blakzen» o «Instalar Blakzen»; si se prueba, el instalador queda a mano en la barra.
2. Barra: muestra las apps abiertas (también Ajustes, Monitor e instalador) y permite anclar y desanclar.
3. Actualizaciones: la comprobación fallaba y decía «comprueba la conexión» aunque hubiera red.
4. Barra de título propia para todas las ventanas (cerrar, maximizar, arrastrar al mosaico).
5. Fondos más trabajados y selector en Apariencia (también fotos propias).
6. Tienda de aplicaciones propia sobre Flatpak + Flathub.

Hecho de la etapa 1:
- Sistema en vivo: `Welcome.qml` sale una vez por arranque (marca en `$XDG_RUNTIME_DIR`) con «Probar Blakzen» o «Instalar Blakzen». En vivo, la barra lleva un botón «Instalar Blakzen» destacado (`Ui.live` = existe `/run/archiso`).
- Barra (`Dock.qml`): las ancladas (`Prefs.data.pinned`) y, detrás, las abiertas. Un punto por ventana; el de la app activa, alargado. Clic: abre o trae al frente (por turnos si hay varias); clic central: ventana nueva; clic derecho: anclar o quitar, nueva ventana, cerrar. Nombre al pasar el ratón. Las ventanas de Blakzen (clase `org.quickshell`) se reconocen por el título; las demás apps usan su icono del tema.
- Actualizaciones: faltaba `fakeroot` (lo necesita `checkupdates`) y el mensaje culpaba a la red ante cualquier error.
- Barras de título: plugin `hyprbars` de hyprland-plugins, empaquetado como `blakzen-hyprbars` (`packages/`) con un parche propio que avisa al empezar y acabar de arrastrar (así el mosaico ve el arrastre y salen las zonas) y que redibuja el título al cambiar de modo. **Depende de la versión exacta de Hyprland:** si Arch actualiza Hyprland antes que nuestro repositorio, el plugin no carga (no hay barras y vuelven los botones de GTK), así que Hyprland y `blakzen-hyprbars` tienen que actualizarse juntos (otro motivo para el repositorio con retraso de la etapa 3).
- Fondos: seis propios en claro y oscuro (`tools/gen_wallpapers.py`) y fotos de Imágenes, en Ajustes → Apariencia.
- Tienda (`Store.qml`): catálogo de Flathub (API v2, en español), detalle con capturas, instalar, quitar y actualizar como Flatpak de usuario, con progreso.

**Etapa 2 — Sistema completo** (Fase 3)
- Paquetes propios (`blakzen-shell`, `bzn-release`…) para que las mejoras lleguen al sistema instalado al actualizar.
- Btrfs con instantáneas antes de cada actualización y vuelta atrás desde Ajustes.
- Bienvenida en el primer arranque.
- Día a día: USB (aviso y montaje), capturas con interfaz, portapapeles y emojis, impresoras, lanzador que busca archivos y calcula, apps básicas que falten.
- Pendientes técnicos: hibernar, entrar directo tras abrir el disco cifrado, particionado manual, RAM, varias pantallas y HiDPI, Secure Boot.

Hecho de la etapa 2:
- `blakzen-desktop` (`packages/blakzen-desktop`, lista de rutas en `rutas`): shell, scripts, fondos, iconos, tema de arranque y ganchos, con la fecha y hora como versión. `build.sh` lo construye siempre y lo quita del `airootfs` de la ISO. Sustituye a la idea de `blakzen-shell` + `bzn-release` (el `os-release` va dentro). Para que llegue a los sistemas instalados falta el repositorio público (etapa 3).
- Btrfs: el instalador crea `@` (sistema), `@home`, `@snapshots`, `@cache` (paquetes descargados) y `@swap`, con `compress=zstd:1`. `bzn-instantanea` hace una copia de solo lectura de `@` antes de cada transacción de pacman (gancho `05-bzn-instantanea.hook`, guarda las 8 automáticas más recientes), junto con el kernel e initramfs de `/boot` (FAT, fuera de Btrfs), para que la copia arranque con su propio kernel. Volver atrás (Ajustes → Sistema → Copias del sistema, o `sudo bzn-instantanea volver NOMBRE` desde una consola) renombra `@` como una copia más y crea un `@` nuevo desde la elegida; se arranca con `rootflags=subvol=@` y el `fstab` no lleva `subvolid`. Falta: elegir una copia desde el menú de arranque si el sistema no llega al escritorio.
- Hibernar: archivo de intercambio del tamaño de la RAM (máx. 32 GB) en `@swap` si el disco tiene al menos 4 × RAM + 40 GB; gancho `resume` y `resume_offset`. «Hibernar» sale en el menú de encendido cuando logind dice que se puede.
- Disco cifrado: greetd entra directamente con la cuenta creada (`initial_session`, solo al arrancar).
- Bienvenida del primer inicio (`FirstRun.qml`): modo, acento y fondo; atajos; Tienda. Una vez por cuenta (`~/.config/blakzen/bienvenida-hecha`); `qs -c blakzen ipc call firstrun open` la repite.
- Día a día: `bzn-captura` (área con slurp, ventana, pantalla; guarda, copia y avisa), lanzador con calculadora, archivos, portapapeles (cliphist) y emojis (`tools/gen_emoji.py`, nombres en español de CLDR), `bzn-usb` (aviso al conectar con «Abrir», monta con udisks), CUPS e Impresoras en Ajustes, apps de GNOME por defecto (`/etc/xdg/mimeapps.list`).
- Sigue pendiente: particionado manual (ahora usa el disco entero), varias pantallas y HiDPI en hardware real, Secure Boot, y la RAM en modo texto.
- Probado en QEMU (UEFI, disco de 64 GB, cifrado, 9 dic 2026): instalación en Btrfs; clave del disco en Plymouth y entrada directa; bienvenida del primer inicio; gancho de pacman (copia antes de instalar, con kernel e initramfs); volver a una copia desde Ajustes con la contraseña de polkit y arrancar en ella (el paquete instalado después desaparece, sin servicios fallidos); hibernar y reanudar con cifrado (en QEMU solo con gráficos 2D: virtio-gpu con VIRGL no deja hibernar); instalar un Flatpak como usuario; aviso al conectar un USB y montaje con udisks desde la sesión.
- Arreglado tras esas pruebas: las apps de Flatpak no salían en el lanzador hasta reiniciar la sesión (`bzn-session` crea antes la carpeta que vigila el shell); ventana «Hyprland updated» desactivada (`ecosystem`); la lista de copias se refresca al terminar una actualización; el instalador deja una única copia, «Sistema recién instalado».
- A vigilar en el portátil: la primera vez que se probó hibernar no reanudó («Image not found»), coincidiendo con escribir la clave del disco antes de que saliera la pregunta; las siguientes, bien. El flujo de actualización desde Ajustes no se ha probado con actualizaciones reales (la ISO era del mismo día).

**Etapa 3 — Distribución** (Fase 4)
- Dónde vive el código (decidido el 10 dic 2026: la organización Blakzen en GitHub), repositorio de paquetes público y firmado con retraso respecto a Arch, ISOs firmadas, web, guía e informe de errores opcional.

Preparado de la etapa 3 (en local; falta decidir el alojamiento):
- `tools/publicar.sh`: con `BLAKZEN_CLAVE` (clave GPG de firma, sin crear todavía) firma paquetes, la base `blakzen.db` e ISO + `SHA256SUMS`, y deja en `publicar/` el árbol a subir y la clave pública. Probado con una clave de usar y tirar.
- La web vive en su propio repositorio, `Blakzen/web` (desde el 10 dic 2026, para publicarla antes que el sistema). Es estática y su portada es el escritorio de Blakzen funcionando en el navegador, con los textos, iconos y fondos del shell.
  - Su `tools/gen_web.py` lee de este repositorio `iso/airootfs` (iconos, emojis y fondos) y la última ISO de `out/`. Si cambian textos, iconos o pantallas del shell, hay que revisar la web.
- Informe de errores: `bzn-informe` y el botón de Ajustes → Sistema crean un texto anonimizado en Documentos. No se envía nada; un envío automático necesitaría servidor y una casilla de consentimiento.
- **Publicado (10 dic 2026), versión 2026.12.10. Segunda ISO, 2026.12.13 (13 dic): la interfaz nueva de `mock/concepto`. Tercera, 2026.12.15 (15 dic): batería Bluetooth, prueba de rendimiento, brillo de monitores externos y escritorio vigilado. Cuarta, 2026.12.19 (19 dic): huellas, hibernar, modo oscuro con horario y Tailscale en la Tienda. Quinta, 2026.12.27 (27 dic): Arch al día, menús de inicio a elegir, escritorios virtuales, efecto cristal y prueba de rendimiento con nota.**
  - Clave de firma `A88A29C3F72B3BAABC7FE62602567C3FCEA3D2AD` (`signing@blakzen.com`).
  - La ISO, su firma, `SHA256SUMS` y su firma están en las releases de `Blakzen/blakzen` (`v2026.12.10`, `v2026.12.13`, `v2026.12.15`, `v2026.12.19`, `v2026.12.27`); la web enlaza siempre a la última.
  - El repositorio `[blakzen]` está en `Blakzen/repo`, que el despliegue de SB (Railpack, `Staticfile`) sirve en `https://dl.blakzen.com`.
  - Para cada versión: `./build.sh`, `tools/desplegar.sh "qué trae"` (firma con la frase de paso, copia `publicar/repo` a `Blakzen/repo` y lo sube) y `gh release create` con `publicar/iso/*`. Después, en `Blakzen/web`, `tools/gen_web.py` (necesita Pillow). Y `tools/gen_novedades.py`: rellena `novedades.json` y `novedades.html` con los commits entre etiquetas `vAAAA.MM.DD` (`git fetch --tags` si faltan en local); los titulares de cada versión (de 3 a 6) se escriben a mano en `novedades.json`, y los de la «próxima versión» pasan solos a la etiqueta nueva. Solo actualizaciones, sin ISO: `tools/build-repo.sh blakzen-desktop` y `tools/desplegar.sh`.
  - Probado en un Arch limpio contra dl.blakzen.com: activa `[blakzen]`, descarga y verifica, y rechaza un paquete manipulado y una base manipulada. La ISO bajada desde los enlaces de la web pasa `gpg --verify` y `sha256sum -c`.
- Repositorio firmado (antes de publicarse, 10 dic 2026). `distribucion.conf` guarda el servidor (`BLAKZEN_SERVIDOR`) y la huella de la clave (`BLAKZEN_CLAVE`); los dos están vacíos hasta decidir dominio y alojamiento. `tools/crear-clave.sh "Blakzen OS <signing@blakzen.com>"` crea la clave y deja la parte pública en `packages/blakzen-keyring/blakzen.asc`. Con ella existe el paquete `blakzen-keyring`: la clave para pacman, `/etc/pacman.d/blakzen-mirrorlist` con el servidor y `bzn-repositorio`, que pone `[blakzen]` (`SigLevel = Required`) antes de `[core]`. `build.sh` lo mete en la ISO y el instalador lo activa solo si hay servidor. Sin clave todo funciona como antes. `publicar.sh` se niega a firmar si `blakzen-keyring` lleva otra clave. Probado en un Arch limpio en Docker con una clave de usar y tirar y un servidor local: activa, actualiza desde `[blakzen]` y rechaza un paquete manipulado y una base firmada con otra clave. No probado aún: ISO completa en la VM con clave.
- Para activarlo: elegir dominio y servidor, rellenar `BLAKZEN_SERVIDOR`, `tools/crear-clave.sh`, `./build.sh`, `tools/publicar.sh` y subir `publicar/` conservando los enlaces (`rsync -a`: `blakzen.db` es un enlace a `blakzen.db.tar.gz`). Guardar fuera del equipo la clave secreta y el certificado de revocación.
- Sistemas ya instalados sin `blakzen-keyring` (el portátil de la primera prueba): `sudo pacman-key --add blakzen.asc && sudo pacman-key --lsign-key <huella>`, después `sudo pacman -U <servidor>/repo/x86_64/blakzen-keyring-….pkg.tar.zst` y `sudo bzn-repositorio activar`.
- Consecuencia de `[blakzen]` delante: pacman toma `quickshell` y `blakzen-hyprbars` de nuestro repositorio aunque Arch publique uno más nuevo. Ya no se sustituyen solos: hay que recompilarlos al ritmo de Qt y Hyprland. Es el retraso controlado que se busca abajo, pero exige mantenerlo.
- **Arch en la fecha probada (10 dic 2026).** Los sistemas instalados no siguen a Arch al día, sino una copia diaria de `archive.archlinux.org` que solo avanza cuando Blakzen la ha probado. Así una Hyprland o una Qt nueva no rompen las barras de título ni el escritorio antes de recompilar.
  - **Cómo llega.** `blakzen-keyring` instala `/etc/pacman.d/blakzen-arch`, y `bzn-repositorio activar` (el instalador, o el propio keyring al actualizarse en un sistema ya instalado) cambia a ella los `Include` de core, extra y multilib. El índice sale de `dl.blakzen.com/arch/…`, que el `Caddyfile` de `Blakzen/repo` redirige a la copia de la fecha aprobada. Los paquetes salen primero del espejo normal (`CacheServer`, pacman 7) y solo los que ya no estén allí, de la copia fechada: la carga para el archivo de Arch es mínima. Las firmas de Arch se siguen comprobando igual.
  - **Construir.** `distribucion.conf` guarda la fecha (`BLAKZEN_ARCH_FECHA`); `build.sh` y `tools/build-repo.sh` usan esa misma copia, así que la ISO y los paquetes compilados casan con lo que reciben los usuarios. Para probar otra fecha sin aprobarla: `BLAKZEN_ARCH_FECHA=2026/12/17 ./build.sh`.
  - **Aprobar una fecha.** `tools/aprobar-arch.sh AAAA/MM/DD` instala los paquetes de Blakzen sobre esa fecha en un contenedor, comprueba que no les falta ninguna biblioteca (quickshell contra Qt) y que `blakzen-hyprbars` es para su Hyprland, y solo entonces cambia la fecha en los dos repos. Si hay paquetes nuevos en `publicar/repo` (hyprbars recompilado), van en el mismo commit que la fecha, para que lleguen a la vez. Probado: rechaza una fecha con otra Qt.
  - **Para volver a Arch al día** en un equipo: en `/etc/pacman.conf`, `Include = /etc/pacman.d/mirrorlist` en core y extra.
  - **Avisos de seguridad** de Arch llegan con el mismo retraso: ante uno urgente, se aprueba una fecha nueva en el momento.

## Riesgos

- **Alcance.** Un escritorio es un proyecto de años. El mock y las fases existen para tener algo usable pronto y no perderse.
- **Apps de terceros.** Electron, Flatpak y apps antiguas nunca encajarán del todo. Se mitiga con temas y eligiendo bien las apps por defecto.
- **Rolling release.** Arch puede romper cosas. Mitigado con Arch en la fecha probada (`tools/aprobar-arch.sh`). Se mira cada semana, nunca pasan más de 14 días sin aprobar una fecha y un fallo grave de seguridad se aprueba en el momento: [ACTUALIZAR.md](ACTUALIZAR.md).
- **Nvidia y hardware raro.** Probar pronto en hardware real, no solo en QEMU.
- **Dependencia de Hyprland.** Mantener el shell independiente del compositor para poder cambiarlo.

## Pendiente para más adelante

- **Bajar el consumo de memoria en modo texto.** Medido en la Fase 0 (8 dic 2026): ~260 MiB según `free` en la ISO live, frente al objetivo de < 150 MiB. Los procesos solo ocupan ~35 MiB; falta averiguar cuánto es kernel y cuánto sobrecarga del sistema live, y medirlo en un sistema instalado en disco. Aplazado por decisión propia hasta después de la Fase 1.
- ~~**Identidad del sistema.**~~ Hecho (8 dic 2026), de momento sin paquete propio:
  - El `os-release` de Blakzen (`ID=blakzen`, `ID_LIKE=arch`, `LOGO=blakzen-logo`) está en `/usr/share/blakzen/os-release`.
  - El hook de pacman `00-bzn-release.hook` lo aplica con `/usr/local/bin/bzn-release` cada vez que se instala o actualiza `filesystem`. Así sobrevive a las actualizaciones y llega también al initramfs.
  - El logo del sistema está en hicolor (`tools/gen_logo.py aplicar C`).
  - Cuando haya repositorio propio, conviene empaquetarlo todo como `bzn-release`.
- ~~**Firmware y wifi.**~~ Hecho (8 dic 2026):
  - La ISO lleva `linux-firmware` (todas sus partes), `sof-firmware` (audio de portátiles), microcódigo Intel y AMD y `wireless-regdb`. Pasa de 1,1 a 1,7 GB.
  - La red la lleva NetworkManager (con wpa_supplicant), en lugar de systemd-networkd. Los DNS van a systemd-resolved.
  - El preset `/etc/systemd/system-preset/10-blakzen.preset` evita que el primer arranque, sin machine-id, vuelva a encender networkd.
  - Probado en QEMU con radios simuladas (`mac80211_hwsim` + `hostapd`, script `.cache/vm/shots/wifi-ap.sh`). Falta probarlo con una tarjeta wifi real.
- ~~**Quickshell y Qt desacompasados.**~~ Resuelto (9 dic 2026): `quickshell 0.3.2-1` de `extra` estaba compilado contra Qt 6.12.0 y la ISO trae 6.12.1 (usa API privada de Qt y avisaba de posibles fallos). `tools/build-quickshell.sh` lo recompila en Docker con el PKGBUILD oficial (código de la réplica de GitHub, pkgrel `1.1`) y lo deja en `repo/`, el repositorio `[blakzen]` que `iso/pacman.conf` pone antes que los de Arch. `build.sh` lo genera si falta. Cuando Arch publique uno nuevo, la actualización lo sustituye sola mientras el sistema instalado no tenga `[blakzen]` (con el repositorio activo manda el nuestro: ver etapa 3); si Qt vuelve a subir antes, se repite el script.
- **Por probar en el portátil:** batería, brillo, teclas especiales, tapa, suspensión real, Bluetooth, wifi real, OpenVPN con un servidor real y el cifrado con el teclado del equipo.

## Siguiente paso

Fase 0: crear el perfil `archiso` y el script de construcción y arranque en QEMU.

### Pendiente del tema de apps (fase 2)

- Iconos: las carpetas ya son propias (tema Blakzen, `tools/gen_icons.py`), pero con el menta fijo. Las apps propias del sistema también (Archivos, Foot, Ajustes de Qt6); Firefox conserva su logo. Cada app nueva que se instale traerá su icono original.
- Modo claro/oscuro y acento: `bzn-style` (lo llama el shell) los lleva a GTK 4 (en vivo, vía `@media (prefers-color-scheme)`), GTK 3, iconos, Firefox (tema claro/oscuro y acento en vivo, vía `blakzen.cfg`, que vigila cada segundo `extensions.activeThemeID`: en el primer arranque de un perfil Firefox vuelve a poner el tema oscuro después del script), foot (en vivo con SIGUSR1/2) y Hyprland, y los guarda en `~/.config/blakzen/`. Las apps que ya están abiertas no actualizan sus iconos hasta reiniciarse (Archivos sigue vivo en segundo plano aunque se cierre su ventana, y el lanzador guarda en caché los iconos de apps hasta reiniciar el shell).
- Panel rápido personalizable (Ajustes → Panel rápido): qué casillas y barras salen y en qué orden, con un interruptor y flechas para subir y bajar cada una (se usa también con el teclado). Casillas: Wi-Fi, Bluetooth, No molestar, Silencio, Micrófono, Modo claro, Luz nocturna, Ordenar ventanas, No suspender, Grabar pantalla, Monitor y Lupa. Barras: Volumen, Brillo (solo con pantalla regulable; se relee al abrir el panel), Micrófono y Color de acento. Se guarda en `quickTiles` y `quickRows` de `ajustes.json`; el catálogo está en `Prefs.quickCatalog` y cada casilla se describe en `QuickPanel.tile()`.
- Monitor del sistema (Ctrl+Mayús+Esc, lanzador o panel rápido): datos de `bzn-stats` (gawk sobre /proc). Un recurso por disco (modelo y particiones con `lsblk`) y, de cada uno, qué apps lo están usando. Por proceso: CPU, memoria, gráfica (`nvidia-smi pmon` en NVIDIA, `/proc/PID/fdinfo` en AMD e Intel), disco (`/proc/PID/io`) y red (`ss`). De los procesos del sistema no se ve el disco ni la red, y la red solo cuenta TCP: el kernel no reparte UDP por proceso sin ser administrador.
- Sistema en vivo: espacio de escritura subido a `cow_spacesize=50%` (256 MB se llenaban con la caché de Firefox) y caché de disco de Firefox desactivada. Al instalar se vuelve a activar (lo hace `bzn-install`).
- Manejo de ventanas (`/usr/share/blakzen/hypr/windows.lua`, capa `SnapOverlay.qml`):
  - Al arrastrar, arriba salen las distribuciones y, debajo, los escritorios (de 1 a 9, Ajustes › Barra y menú): soltar la ventana sobre un número la lleva allí. Las medidas de esa barra están repetidas en `windows.lua` y `SnapOverlay.qml` y tienen que coincidir.
  - Por defecto, mosaico.
  - Al arrastrar una ventana (Super + arrastrar, o la barra de título si la app la dibuja) aparecen zonas sugeridas: los bordes de la pantalla (mitades, esquinas en cuartos, arriba maximiza) y una barra de distribuciones arriba (½·½, ⅔·⅓, ⅓·⅔, cuartos, maximizar y «volver al mosaico»).
  - Una ventana del mosaico arrastrada fuera de las zonas propone su hueco en el mosaico (la mitad de la ventana bajo el cursor, partida como lo hace dwindle) y se queda ahí al soltarla. Una libre se queda libre donde cae. Con Alt no se sugiere nada y cualquiera queda libre, con su último tamaño libre.
  - En modo mosaico, las zonas también colocan las ventanas del mosaico sin sacarlas de él:
    - mitades y tercios: un corte en la raíz de dwindle (`movetoroot`, `swapsplit`, `splitratio … exact`);
    - cuartos: su columna de media pantalla más una compañera de la otra columna (con una sola ventana más, se queda en media pantalla);
    - maximizar: pantalla completa «maximizada», que respeta la barra; Super + ↓ la devuelve.
    Las ventanas libres siguen encajando libres.
  - Como el clic llega cuando Hyprland ya ha levantado la ventana, el módulo apunta en cada evento (foco, abrir, cerrar, cambiar de espacio) qué ventanas están en el mosaico.
  - Super + ↑/↓ maximiza o la devuelve al mosaico. Super + ←/→ la mueve por el mosaico, o la encaja en una mitad si es libre. El foco pasa a Super + Alt + flechas.
  - El borde de cualquier ventana sirve para redimensionarla, y las libres se imantan entre sí.
  - «Ordenar ventanas» en el panel rápido apaga el mosaico: todas pasan a libres, sin moverse; al reactivarlo, vuelven las que soltó el sistema. Se guarda en `~/.config/blakzen/tiling`.
  - Limitaciones: Lua de Hyprland no tiene eventos de ratón, así que el arrastre se sigue con un temporizador de 16 ms activo solo mientras el botón está pulsado; las zonas no consideran varios monitores a la vez (sí el monitor bajo el cursor).
- Pantalla de inicio de sesión (`greeter.qml`, lanzada por `/usr/local/bin/bzn-greeter` en un Hyprland mínimo con `/usr/share/blakzen/greeter/hyprland.lua`):
  - Muestra reloj, usuarios (UID 1000–59999; con varios, se elige con las flechas o pulsando su nombre) y la contraseña. También reutiliza el fondo y el tema del escritorio y tiene botones de reiniciar y apagar.
  - Avisa del bloqueo de `pam_faillock` tras tres fallos.
  - En el sistema en vivo se entra directamente (`initial_session`) y el greeter aparece al cerrar sesión. Al instalar se quita (lo hace `bzn-install`).
  - El greeter usa el tema por defecto (oscuro, menta): no puede leer el modo y el acento de cada usuario.
  - La cuenta `blakzen` del sistema en vivo no tiene contraseña, así que PAM acepta cualquiera.
- Paleta Qt (qt6ct) sin probar: no hay ninguna app Qt instalada.
- Diálogos GTK3 y selector de archivos del portal sin revisar.
- Instalador (app «Instalar Blakzen» del sistema en vivo, `Installer.qml`; trabajo real en `/usr/local/bin/bzn-install`):
  - Pasos: bienvenida, disco, cuenta (nombre, usuario sugerido, contraseña, equipo), región (zona horaria, idioma y teclado, con un campo para probarlo; el teclado elegido se aplica ya en el vivo), resumen con confirmación de borrado e instalación con progreso.
  - Solo disco completo: GPT con `/boot` FAT32 de 1 GiB y raíz ext4. Arranca con systemd-boot en UEFI o extlinux en BIOS (probados los dos en QEMU).
  - Sin red: copia el propio sistema en vivo (squashfs) y deshace lo que es solo del modo en vivo (autologin, sudo sin contraseña, hooks de archiso, caché de Firefox). La cuenta `blakzen` se sustituye por la del usuario, que entra en `wheel`; root queda bloqueada.
  - `bzn-install --list` da los discos en JSON (sin el USB de arranque y sin los de menos de 12 GB). La app lo lanza con `sudo -n` y le pasa la contraseña por stdin.
  - Antes de particionar se borran las firmas de cada partición vieja y, después, el principio de las nuevas (`wipefs` y 16 MiB a cero); el núcleo olvida los Btrfs anteriores (`btrfs device scan --forget`) y se formatea sin TRIM (`mkfs.btrfs -K`). Así se instala encima de otra instalación sin el «Structure needs cleaning» al montar que salió en el portátil (10 dic 2026). Si el montaje falla igualmente, el error lleva las últimas líneas de `dmesg`.
  - En los campos de la cuenta, Tab, Mayús + Tab e Intro saltan de campo y seleccionan el texto del nuevo (el usuario propuesto se sustituye al escribir); el cursor empieza en «Tu nombre».
  - Idioma (`--lang`, uno de los generados en `locale.gen`) → `/etc/locale.conf`. Teclado (`--keymap es | us/intl…`) → Hyprland del usuario (`~/.config/blakzen/ajustes.json` y `hypr.lua`), la pantalla de inicio de sesión y `vconsole.conf`.
  - Cifrado opcional (`--encrypt`): LUKS2 en la raíz con la contraseña de la cuenta, hook `encrypt` en el initramfs y `cryptdevice=` en el arranque. La contraseña se pide en la pantalla de Plymouth (texto y un punto por carácter; `Image.Text` de Plymouth solo pinta bien ASCII). Probado en QEMU de principio a fin.
  - Con cifrado se escribe la contraseña dos veces (disco e inicio de sesión); se podría entrar directo tras abrir el disco.
  - Falta: particionado manual o junto a otro sistema.
- Red en el shell (`Net.qml`, módulo `Quickshell.Networking` sobre NetworkManager):
  - La barra muestra un icono de cable, de wifi según la intensidad o de wifi apagada.
  - En el panel rápido, la casilla Wi-Fi la enciende o la apaga, y debajo salen hasta seis redes (busca solo con el panel abierto).
  - Una red abierta o guardada se conecta con un clic. Una protegida pide la contraseña en la propia fila. Si la contraseña falla, la conexión se olvida y se vuelve a pedir.
  - Una red conectada o guardada ofrece Desconectar/Conectar y Olvidar.
  - El instalador copia al disco las wifis guardadas en el sistema en vivo.
  - Red oculta (Ajustes → Red): nombre, con o sin contraseña. `scripts/hidden-wifi.sh` crea una conexión del usuario (`connection.permissions user:…`, no pide contraseña de administrador) y la contraseña llega por stdin y `passwd-file`, nunca en la línea de órdenes. Si no conecta, no se queda guardada.
  - VPN (Ajustes → Red): importar WireGuard (`.conf`) u OpenVPN (`.ovpn`, paquete `networkmanager-openvpn`) de entre los archivos que haya en Descargas, Documentos o la carpeta personal (`scripts/vpn-files.sh`); activar con un interruptor y quitar. Importar y quitar son cambios de sistema: polkit pide la contraseña. Una OpenVPN con usuario y contraseña los pide en la propia fila (la contraseña por stdin). Con una VPN activa, la barra muestra un escudo. La lista se refresca con `nmcli monitor`.
  - Probados en QEMU: red oculta (hostapd con `ignore_broadcast_ssid`) y WireGuard (importar, activar, desactivar, quitar). Falta probar OpenVPN con un servidor real.
  - Falta: redes ocultas, WPA-Enterprise (eduroam), compartir conexión y VPN.
- Ajustes (`Settings.qml`; Super + I, el engranaje del panel rápido o «Ajustes» en el lanzador):
  - **Red:** wifi (la misma lista que el panel, `WifiList.qml`) y estado del cable.
  - **Pantalla:** resolución y tamaño (100–200 %) por pantalla, más el brillo en portátiles (vía logind, sin permisos extra). Un cambio de resolución o tamaño se deshace solo a los 15 s si no se confirma.
  - **Sonido:** volumen, silencio y dispositivo de salida y de entrada (PipeWire).
  - **Apariencia:** modo claro u oscuro, color de acento y ocultar la barra.
  - **Ventanas:** mosaico o libres, y la lista de atajos de teclado.
  - **Teclado y ratón:** distribución del teclado (11 opciones), velocidad del puntero, desplazamiento natural y tocar para hacer clic.
  - **Fecha y hora:** hora automática (NTP) y zona horaria. Las dos piden la contraseña de administrador.
  - **Acerca de:** equipo, procesador, memoria, gráficos, disco y versiones. En el sistema en vivo, un botón para instalar.
  - Lo que vive en Hyprland (teclado, ratón, pantallas) se guarda en `~/.config/blakzen/ajustes.json` (`Prefs.qml`). Se traduce a `~/.config/blakzen/hypr.lua`, que `hyprland.lua` carga al final, y se aplica en caliente con `hyprctl eval`.
  - Agente de polkit propio (`Auth.qml`): un diálogo pide la contraseña cuando algo necesita permisos de administrador. Los mensajes habituales están traducidos al español.
  - **Cuenta:** nombre visible (`usermod -c`) y contraseña (`chpasswd`), las dos con `pkexec`. Ajustes deja en `Ui.authHint` el motivo para que el diálogo de contraseña lo explique.
  - **Idioma y hora** (antes «Fecha y hora»): idioma del sistema con `localectl` (11 idiomas generados en la ISO); se aplica al volver a entrar. El escritorio de Blakzen solo está en español.
  - **Apps por defecto:** navegador, archivos, correo, imágenes, vídeo, música, PDF y texto, con las apps instaladas que los abren (`scripts/default-apps.sh`) y `xdg-mime default`.
  - **Sistema** (antes «Acerca de»): nombre del equipo editable (`hostnamectl`) y actualizaciones (`checkupdates` de pacman-contrib para buscar, `pkexec pacman -Syu` para instalar, con la última línea como progreso; pide reiniciar si cambia el kernel u otra pieza base). No sale en el sistema en vivo.
  - En el sistema en vivo, una regla de polkit (`49-blakzen-live.rules`, la borra el instalador) deja hacer cambios de administrador sin contraseña, como ya pasaba con sudo.
  - Falta: disposición de varias pantallas, foto de la cuenta, varios usuarios.
  - «Ajustes de Qt6» (qt6ct) queda oculto en el lanzador para no confundirlo con Ajustes.
- Notificaciones (`Notifs.qml`: el propio shell es el servidor `org.freedesktop.Notifications`, sin dunst ni mako):
  - Los avisos salen arriba a la derecha en la pantalla activa (`NotifPopups.qml`), hasta cuatro a la vez. Se cierran solos a los 6 s (o lo que pida la app); con el ratón encima, esperan.
  - Cada tarjeta (`NotifCard.qml`) muestra icono y nombre de la app, hora, título, texto con formato básico, imagen y botones de acción. Un clic en la tarjeta lanza la acción por defecto.
  - Los urgentes llevan borde rojo, no se cierran solos y salen también con «No molestar».
  - El historial vive en el panel rápido, con «Borrar todo». La barra muestra una campana con punto si hay algo sin ver, y tachada con «No molestar».
  - Ajustes → Notificaciones: «No molestar», un aviso de prueba y silenciar cada app (se guarda en `ajustes.json`).
  - `qs -c blakzen ipc call notifs toggleDnd` · `notifs clear`. `libnotify` añade `notify-send`.
  - En el panel se agrupan por app: se ve la última, «+N más de App» despliega el resto y «Borrar las N» limpia el grupo.
  - El historial se guarda en `~/.local/state/blakzen/notificaciones.json` (hasta 100, sin las pasajeras) y vuelve al entrar de nuevo, solo como texto (las acciones mueren con la app que las ofrecía). Tras recargar el shell no se duplican.
  - Sonido propio (`sounds/aviso.wav`, dos notas generadas, con `pw-play`) en cada aviso que sale en pantalla. Se puede quitar en Ajustes y no suena si la app pide silencio (`suppress-sound`) o trae su propio sonido.
  - Falta: respuesta en línea.
- Energía (`Power.qml`, `Idle.qml`, `Lock.qml` y `LockScreen.qml`):
  - Pantalla de bloqueo propia (ext-session-lock): reloj, usuario y contraseña comprobada con PAM (`/etc/pam.d/blakzen-lock`), con botones de suspender y apagar. Mismo estilo que el login. Avisa a logind (`LockedHint`).
  - Se bloquea con Super + L, con «Bloquear» del panel, con `loginctl lock-session`, al apagarse la pantalla por inactividad (se puede quitar) y siempre antes de suspender. Para lo último hay un bloqueo de suspensión de tipo «delay» que se suelta cuando la pantalla de bloqueo ya está puesta (cubre cerrar la tapa).
  - La pantalla de bloqueo va en su propio proceso (ver «Cada pieza en su proceso»). Si se cae con la sesión bloqueada, Hyprland la mantiene bloqueada y el vigilante la vuelve a abrir, que se bloquea sola (`misc.allow_session_lock_restore`).
  - Inactividad: apagar la pantalla (2–30 min, 5 por defecto) y suspender (15 min con batería, 1 h enchufado). Respeta a las apps que lo impiden (vídeo, videollamadas).
  - Batería (UPower): icono y porcentaje en la barra (en rojo por debajo del 15 %); en Ajustes, carga, tiempo restante y salud. Avisos al 15 % y, urgente, al 5 %.
  - Modos de energía (power-profiles-daemon): Ahorro, Equilibrado y Rendimiento (este último solo si el equipo lo admite).
  - El panel rápido lleva Bloquear, Suspender, Reiniciar, Apagar y Salir.
  - Quickshell 0.3.2: un `IdleMonitor` no recoge los cambios de `timeout` ni funciona dentro de un singleton. `Idle.qml` vive en el árbol del shell y crea el monitor de nuevo cuando cambia el tiempo.
  - Suspender en QEMU funciona, pero la VM se cuelga poco después de despertar (gráficos virtuales). El flujo de bloqueo se probó con una suspensión simulada; falta probarlo en un portátil real.
  - «No suspender» en el panel rápido: un inhibidor de inactividad (en la barra) que evita apagar la pantalla y suspender.
  - Tapa (Suspender / Bloquear / Nada) y botón de encendido (Preguntar / Suspender / Apagar). Hyprland pasa los eventos al shell (`switch:on:Lid Switch`, `XF86PowerOff`) y el shell toma bloqueos «block» de logind (`handle-lid-switch` solo si la tapa no es «Suspender»; `handle-power-key` siempre). «Preguntar» abre un menú de apagado propio (`PowerMenu.qml`).
  - Todos los bloqueos de logind duran lo que el shell (`systemd-inhibit … tail --pid=$PPID`): si se cae, no deja el botón de encendido sin efecto.
  - La pantalla se oscurece 20 s antes de apagarse (`Dim.qml`); cualquier movimiento lo deshace.
  - Teclas especiales (volumen, silencio, micrófono, brillo, reproducir/siguiente/anterior): las atiende el shell (`Osd.qml`, vía `qs ipc call keys press …`) con PipeWire, logind y MPRIS, y muestra un indicador sobre la barra. Brillo en `Brightness.qml` (también lo usa Ajustes).
  - Falta: hibernar (hace falta swap) y probar tapa, brillo y teclas en un portátil real.
- Bluetooth (`Bt.qml`, `BtList.qml`, módulo `Quickshell.Bluetooth` sobre BlueZ):
  - Casilla en el panel rápido (con flecha para desplegar los dispositivos; lo mismo la de Wi-Fi), icono en la barra y sección en Ajustes con «Mis dispositivos» y «Cerca».
  - Un clic empareja (y marca de confianza, para que se reconecte solo) o conecta; en uno conectado, Desconectar y Olvidar. Muestra la batería de los auriculares que la informan.
  - Solo busca con el panel o la página abiertos, y el equipo solo es visible para otros con la página de Ajustes abierta.
  - Agente de emparejamiento: `bluetoothctl` en modo NoInputNoOutput (acepta los emparejamientos normales). Un teclado que pida teclear un código no se puede emparejar todavía.
  - Sin probar con un adaptador real: la VM no tiene, y la interfaz se revisó con dispositivos simulados.

### Coherencia de las apps (9 dic 2026)

La idea: una sola forma de ventana y un solo sitio para configurar. Lo que es pequeño lo hace Blakzen; lo grande (gestor de archivos, visores, navegador) se queda en GNOME/Firefox, adaptado, porque rehacerlo serían meses por app y acabaría peor.

- **Marco de ventana.**
  - El plugin de barras (`blakzen-hyprbars`, `packages/blakzen-hyprbars/blakzen.patch`) no pone barra a las apps que dibujan la suya: mira qué pidió cada app por `xdg-decoration` o por el protocolo de decoración de KDE. Así acierta también con las apps que se instalen desde la Tienda, sin listas.
  - GTK 4 y libadwaita dibujan su propia barra, con botones que imitan los de Blakzen (círculos gris y rojo; el símbolo sale al pasar por encima). El estilo está en `/usr/share/blakzen/gtk/gtk4.css`, generado por `tools/gen_gtk.py`. `bzn-style` lo copia al perfil en cada inicio, así llega con las actualizaciones y lo ven también las apps de Flatpak (`flatpak override`).
  - Las ventanas de Blakzen (Ajustes, Tienda, Instalador, Monitor, Calculadora, Descomprimir) no llevan barra de Hyprland (regla en `windows.lua`). Dibujan sus propios botones y se arrastran desde arriba con `WinChrome.qml`, que usa `startSystemMove`, así que salen las zonas de colocación de siempre.
  - La barra lateral es un panel redondeado dentro de la ventana, sin líneas de corte.
  - Las ventanas que aún llevan barra (terminal, Firefox) la tienen del color del fondo de la ventana.
  - Las apps GTK 3 llevan los mismos círculos (en la paleta que `bzn-style` copia a `gtk-3.0/blakzen-colors.css`). GTK 3 no deja cambiar el símbolo por CSS: el de maximizar es un cuadrado y no un +, y solo sale en el botón que tiene el ratón encima.
- **Ajustes, único sitio.**
  - Impresoras dentro de Ajustes: Avahi e ipp-usb, IPP Everywhere sin controladores, predeterminada, prueba, cola y añadir por dirección. Fuera system-config-printer.
  - El lanzador encuentra las secciones de Ajustes al escribir («impresora», «wifi», «fondo»…).
  - Las herramientas sueltas que traen los paquetes (CUPS, Qt, lstopo, Avahi…) quedan ocultas con entradas `NoDisplay` en `/usr/local/share/applications`, que van en `blakzen-desktop`.
- **Apps propias.**
  - Calculadora (`Calculator.qml`), que sustituye a la de GNOME.
  - Descomprimir (`bzn-extraer` + `Extract.qml`, con bsdtar), que sustituye a File Roller. Comprimir ya lo hace Archivos.
- **Iconos.** Visores, editor y reproductores llevan la baldosa de Blakzen. Firefox conserva su logo.
- **Firefox.** Las pestañas van en la barra de título (`browser.tabs.inTitlebar` en `policies.json`, como valor por defecto: el usuario puede cambiarlo en «Personalizar barra»). Sus botones son los círculos de Blakzen, con una hoja de estilo que registra `blakzen.cfg` solo para la ventana del navegador. Se arrastra desde el hueco libre de la barra de pestañas, con las zonas de colocación.
- **Pendiente.**
  - Impresoras de la red: con una simulada (`ippeveprinter`) se comprobó que aparecen solas en Ajustes y que CUPS resuelve su nombre `.local` (hizo falta `nss-mdns` y quitar el mDNS de systemd-resolved, que chocaba con Avahi). Imprimir en ella no se pudo probar porque el propio simulador responde con errores; falta una impresora real en la red.

### Uso diario (9 dic 2026)

- **Luz nocturna** (Ajustes › Pantalla, panel rápido, lanzador): hyprsunset, siempre o con horario (21:00–7:00 de fábrica, de media en media hora) y calidez de 2500 a 5500 K, que cambia en vivo. `NightLight.qml` arranca hyprsunset y lo relanza si se cae. Necesita una gráfica que permita corregir el color (CTM): las virtuales no lo permiten y Ajustes lo dice («no disponible»). Falta verla en el portátil.
- **Grabar la pantalla** (Super + Mayús + R, panel rápido o lanzador): wf-recorder; un clic graba la pantalla entera y arrastrar, un área (slurp). Mientras graba, la barra muestra un punto rojo y el tiempo; un clic la para. Se guarda en Vídeos/Grabaciones y avisa con un fotograma, «Abrir» y «Ver en carpeta». Sin sonido de momento.
- **Vista rápida**: Espacio en Archivos (sushi, GTK 4, con el estilo de Blakzen). En la barra cuenta como una ventana más de Archivos.
- **Lanzador**: busca archivos hasta 6 carpetas de profundidad, sin las ocultas ni las de código (`node_modules`…), y pone primero los que empiezan por lo escrito. También encuentra «Grabar la pantalla» y «Luz nocturna».
- **Copias de la carpeta personal** (Ajustes › Copias, al estilo de Time Machine), con `bzn-copias` y `Backup.qml`:
  - Se elige un disco externo. Si no está preparado, Blakzen lo borra (avisando antes y con contraseña) y crea un Btrfs «Copias Blakzen» comprimido. Uno que ya tiene copias de Blakzen se usa tal cual. Nunca ofrece el disco del sistema ni el USB de la versión en vivo, y el script lo vuelve a comprobar antes de borrar.
  - Con el disco conectado se copia solo cada hora (rsync). Cada copia es una carpeta con su fecha en `Copias de Blakzen/EQUIPO-USUARIO`, que se abre en Archivos («Ver las copias»). Lo que no cambia se enlaza con la copia anterior y no ocupa sitio dos veces.
  - Se guardan todas las del último día, una por día del último mes y una por semana de antes; si el disco pasa del 90 %, se borran las más antiguas (siempre quedan dos).
  - Sin la caché, la papelera ni las apps de Flatpak. Avisa si una copia automática falla (y espera una hora para reintentar) o si hace una semana que no se copia.
  - Probado en QEMU con una memoria USB simulada: preparar, copia completa e incremental, desconectar, dejar de usar y volver a elegir el disco sin perder las copias.
  - Cifrado (de fábrica al preparar un disco): LUKS2 con la contraseña que se elige, y dentro el mismo Btrfs. Este equipo la guarda en `~/.local/share/blakzen/copias-clave` (solo la lee el usuario), así que las copias automáticas no la piden. El disco se abre con udisks solo mientras copia y se vuelve a cerrar. Un disco cifrado de otro equipo (o de antes de reinstalar) pide su contraseña para usarlo. La contraseña nunca va en la línea de órdenes, solo por la entrada del proceso. Probado en QEMU: preparar cifrado, copiar, contraseña incorrecta y correcta, «Ver las copias».
  - Falta: restaurar la carpeta entera (al instalar de nuevo, por ejemplo), cambiar la contraseña del disco y ver la barra de progreso con una copia larga.
- Apps en segundo plano (bandeja del sistema, el estándar StatusNotifierItem que ya trae Quickshell): ni una fila de iconos que crece como en Windows ni la barra de arriba de macOS. Una sola cápsula junto a la hora con los iconos apilados (tres como mucho y «+N»), que solo aparece si hay alguna. Las que piden atención van delante, con un punto de color. Un clic abre la lista «En segundo plano» con el nombre y el estado de cada una (su descripción, «Pide atención»); clic en la fila abre la app, clic derecho o «›» muestra su menú dentro de la misma lista (con submenús, casillas y opciones). Si el icono no existe en el tema, su inicial en vez del damero magenta. Probado en QEMU con apps de prueba (Python + D-Bus).
  - Ajustes › Notificaciones › «En segundo plano»: un interruptor por app para no mostrarla en la barra. Se guarda por título (las apps de Electron comparten el mismo id) en `trayHidden` de ajustes.json, con el nombre, para que una oculta siga en la lista aunque no esté abierta y se pueda volver a mostrar.
  - Falta: probar con apps reales (Discord, Nextcloud, Steam).
- Pendiente: grabar con sonido (del sistema o del micrófono), varias pantallas.

### Accesibilidad (10 dic 2026)

Ajustes › Accesibilidad (también desde el lanzador). `A11y.qml` lo lleva al resto del sistema.

- **Tamaño del texto** (100, 115, 130 y 150 %): en Blakzen, todos los tamaños de letra pasan por `Theme.px()`; en GTK y Firefox, `text-scaling-factor`. El panel rápido y los menús de la barra se ensanchan con el texto, y las filas de Ajustes con un control ancho lo ponen debajo del texto en vez de aplastarlo.
- **Alto contraste**: en Blakzen, fondos opacos, texto puro y bordes marcados (`Theme.contrast`); en GTK 4, `high-contrast` de gsettings y una paleta propia en `gtk4.css` con `@media (prefers-contrast: more)`, porque la de Blakzen pisaba la de libadwaita. GTK 3 se queda como está.
- **Menos animaciones**: Hyprland sin animaciones (`hypr.lua`), `enable-animations` en GTK y todas las duraciones de Blakzen por `Theme.dur()`, que da 0.
- **Lupa**: el zoom de Hyprland alrededor del puntero (`cursor:zoom_factor`). Super + Alt + 8 la enciende y la apaga, Super + Alt + «+» y «−» acercan y alejan de medio en medio. No se guarda entre sesiones; sí el último aumento.
- **Lector de pantalla**: Orca con speech-dispatcher y espeak-ng (paquetes nuevos), Super + Alt + S o el interruptor. Lee Archivos, Firefox y las apps GTK, y también Blakzen:
  - Ajustes se recorre con el teclado: flechas en la barra lateral (cambian de sección), Tab por los controles, Espacio o Intro para elegir, con un aro de foco visible. Los componentes (`Switch`, `Button`, `Segmented`, `Option`, `Slider`, `TimeBox`, `Field`) llevan papel y nombre para AT-SPI; el nombre sale del título de su fila (`win.rowOf`) y la explicación va como descripción.
  - El lanzador, los avisos y el indicador de volumen y brillo usan `Accessible.announce()` (Qt 6.8): lo elegido en el lanzador («Firefox, Navegador web, 1 de 7»), cada aviso al llegar y cada cambio de volumen o brillo.
  - Los botones de la barra tienen nombre («Panel rápido. Son las 09:05, 1 aviso sin ver»).
  - Si Orca ya está en marcha (la barra se ha reiniciado), se adopta con `tail --pid` en vez de relanzarlo: la voz no se corta.
- Probado en QEMU: los cuatro tamaños, alto contraste en modo oscuro (Blakzen y Archivos), menos animaciones, lupa con los atajos, Orca arrancando y mandando voz a PipeWire (no se oyó: la VM no tiene salida de sonido). Lo que dice Orca se comprobó con su registro (`orca --debug-file`, «SPEECH OUTPUT»): Ajustes con teclado, lanzador, avisos y volumen.
- De paso: el parche de hyprbars tumbaba Hyprland al cerrarse una app de golpe con otra ventana en mosaico (leía un `xdg_toplevel` ya destruido). Arreglado en `blakzen-hyprbars` 0.57.2-5.
- Falta: llegar con el teclado al panel rápido y a la barra; el resto de ventanas de Blakzen (Tienda, Monitor, instalador) con teclado y lector; teclado en pantalla; alto contraste en modo claro sin revisar a ojo; la lupa sigue al puntero pero no al foco del teclado.

### Tras la prueba en el portátil: asistente, actualizaciones y dispositivos (10 dic 2026)

- **Códecs**: `gst-libav`, `gst-plugins-bad` y `gst-plugins-ugly` (H.264, H.265, AAC, MP3… en el reproductor, que es GStreamer) y vídeo acelerado de Intel (`intel-media-driver`, `libva-intel-driver`; AMD ya lo trae Mesa). Van en la ISO y como dependencias de `blakzen-desktop`, así llegan también a lo ya instalado. Al publicar, ojo con las patentes en algunos países: Fedora o Ubuntu los ofrecen como casilla aparte.
- **Asistente del primer inicio** (`FirstRun.qml`, por pasos): aspecto, conexión (solo si no hay), navegador, actualizaciones y controladores (`SystemStep.qml`), lo básico y listo.
  - Navegador: Firefox (de serie), Chrome, Chromium, Brave, Edge o Vivaldi, de Flathub en la cuenta (sin clave) con `bzn-navegador instalar`. Queda por defecto (`xdg-settings` y los tipos web), en la barra en el sitio de Firefox y en Super + B (`bzn-navegador abrir`, que abre el navegador por defecto).
- **Navegadores de Chromium y la barra de Blakzen**: traen su propia barra con pestañas y botones que no se pueden retocar como los de Firefox. `bzn-navegador preparar` les activa «Usar la barra de título y los bordes del sistema» (`browser.custom_chrome_frame = false` en su `Preferences`; en Vivaldi, `use_native_decoration`) antes del primer arranque, y así Hyprland les pone la barra de Blakzen. Solo si el usuario no lo ha tocado; se puede quitar en el navegador. Lo hacen el asistente y la Tienda al instalar uno.
- **Actualizaciones** (Ajustes › Actualizaciones; `Updates.qml` y `bzn-actualizaciones`):
  - Todo junto: sistema (pacman, con `checkupdates`, sin permisos), apps (Flatpak) y firmware (fwupd/LVFS).
  - Busca solo a los 3 minutos de entrar y cada 6 horas (si hay conexión y no está en pausa) y avisa una vez por cada lote nuevo. Nunca instala sin preguntar. Pausa de una semana.
  - «Reiniciar y actualizar», como Windows Update: descarga ya (`pacman -Syuw`) y deja el enlace `/system-update`. Al reiniciar, systemd arranca en `system-update.target` y `blakzen-actualizacion.service` instala (`pacman -Su`, sin red ni sesión), con el progreso en Plymouth, y reinicia. La marca se quita antes de empezar: si algo falla, el siguiente arranque es normal. «Actualizar ahora» sigue disponible.
  - Antes de instalar, el hook de pacman guarda una copia del sistema (`bzn-instantanea`), como ya hacía.
  - Historial desde `/var/log/pacman.log`. En el sistema en vivo solo se busca (no hay servidores de Arch configurados).
  - `qs ipc call updates check | count`.
- **Dispositivos** (Ajustes › Dispositivos; `bzn-dispositivos`): lo que hay (PCI y USB desde `/sys`, con su controlador en uso), controladores adicionales y firmware.
  - Adicionales, de una lista cerrada: NVIDIA (`nvidia-open`, solo de la serie GTX 16 / RTX 20 en adelante, id ≥ 0x1e00: a las anteriores las dejaría sin imagen), wifi Broadcom (`broadcom-wl`), HP (`hplip`) y lector de huellas (`fprintd`). Se instalan con `pkexec bzn-dispositivos instalar CLAVE`.
  - Firmware: lo que fwupd sabe actualizar, sin los certificados del arranque seguro.
- Probado en QEMU, sobre un sistema instalado:
  - El asistente completo, con Chrome instalado desde él. Queda por defecto, en la barra y con `custom_chrome_frame` a `false`.
  - «Reiniciar y actualizar» con un paquete rebajado a mano: lo descarga, pide la contraseña y deja la marca. Al reiniciar, guarda la copia del sistema, instala y vuelve a arrancar (con `SuccessAction=reboot`).
  - Dispositivos.
- El Chrome de Flathub enseña sus términos al abrirse por primera vez; eso lo acepta cada uno.
- Falta probar en hardware real: NVIDIA, Broadcom y el firmware de fwupd (depende de que el fabricante lo publique en LVFS). Tampoco se ha visto el progreso en Plymouth: en la VM no hay pantalla de arranque gráfica.

### El escritorio no se queda en negro: vigilante e informes de errores (14 dic 2026)

- **Lo que pasó** en el PC: unos 30 s después de volver de la suspensión, Ajustes dejó de responder. «Terminar» en el aviso de Hyprland mata el proceso entero, y barra, fondo, avisos, Ajustes y bloqueo van todos en el mismo `qs -c blakzen`. Como nadie lo volvía a abrir, la pantalla se quedó en negro. El registro del shell vive en `/run` y se perdió al reiniciar, así que no se sabe qué lo colgó (la NVIDIA al despertar es la primera sospecha).
- **`bzn-escritorio`** abre el shell y lo vigila:
  - Si se cierra, lo vuelve a abrir enseguida (no si sale bien con `qs kill` ni si se va Hyprland).
  - Cada 5 s le pregunta si responde (`qs ipc show`, que necesita el hilo principal). Si no contesta, apunta en qué está cada hilo (`/proc/…/task/*/wchan`, sin pararlo). A los 30 s lo cierra con ABRT, para que quede la pila en `coredumpctl`, y lo vuelve a abrir.
  - Tres cierres seguidos nada más abrirse: deja de insistir y pregunta con `hyprland-dialog`, que no depende del shell (volver a intentarlo, una terminal o cerrar la sesión).
  - Un vigilante por sesión (flock). Si ya hay un shell abierto, vigila ese. `bzn-escritorio reiniciar` lo reabre sin informe; `tools/vm.py reload` ya lo usa.
  - Se le quita a Quickshell su propio aviso de fallos (`QS_DISABLE_CRASH_HANDLER`): está en inglés y manda a su web.
- **Quién lo lanza**: `hyprland.lua` nuevo (`skel = 3`). Para los `hyprland.lua` de antes, que abren `qs -c blakzen` ellos mismos y que las actualizaciones no tocan, `windows.lua` cambia esa orden por el vigilante (envuelve `hl.exec_cmd`). Además el shell lo lanza al cargar (sale solo si ya hay uno), así una sesión recién actualizada queda vigilada sin volver a entrar.
- **Pantalla de bloqueo**: si el shell se reabre con la sesión bloqueada, se bloquea otra vez. logind lo recuerda (`LockedHint`) y Hyprland mantiene la sesión cerrada mientras tanto (`allow_session_lock_restore`).
- **Informes** (`bzn-informe escritorio | lista | enviar | borrar`), en `~/.local/state/blakzen/informes`, los 20 últimos:
  - Qué pasó y cuándo, si acababa de despertar, cómo terminó, sistema y gráfica con su controlador, los hilos mientras no respondía, la pila del volcado, los últimos mensajes del shell y los avisos del sistema de los 5 minutos anteriores.
  - Sin usuario, nombre del equipo, MAC ni IP. De una racha de cierres, solo el primero y el del final.
  - Cuando el shell vuelve, un aviso lleva a Ajustes › Sistema: los cierres guardados con «Ver» (el texto exacto que se mandaría), «Enviar» o «Copiar», y «Borrar todos». Nada se envía solo.
  - El envío es un POST de texto a `BLAKZEN_INFORMES` (`distribucion.conf` → `/usr/share/blakzen/informes.conf`), igual que la encuesta. Solo manda archivos de esa carpeta. Mientras esté vacío, solo se copian.
- Probado en el PC con una configuración de Quickshell de prueba, sin tocar el escritorio en marcha: un cuelgue de 60 s en el hilo principal (lo detecta, lo cierra con volcado y lo reabre), `kill -9`, `kill -TERM` (sin informe), `reiniciar`, `qs kill` (no se reabre), un bucle de SIGSEGV (ventana y sus tres respuestas) y adoptar un shell ya abierto. Ajustes › Sistema, cargado aparte con y sin destino, y el envío contra un servidor local.
- En el PC, ya instalado (blakzen-desktop 2026.12.14.2149): al entrar, Hyprland abre el vigilante y este el shell (el `hyprland.lua` de antes pasa por `windows.lua`); tras un `kill -9` el shell vuelve en el mismo segundo y queda el informe. El aviso de vuelta no llegó la primera vez: el vigilante lo mandaba en cuanto el shell contestaba, y `notify-send` falla sin decir nada si el servidor de avisos (el propio shell) aún no está en D-Bus. Ahora espera a que `org.freedesktop.Notifications` sea del shell nuevo y apunta en el registro si falla; probado de nuevo en el PC, llega.
- Falta:
  - El servidor que reciba los informes.
  - El bloqueo al reabrirse con la sesión bloqueada, sin probar.
  - El greeter: si su shell se cierra, ya sale de Hyprland y greetd lo relanza, pero un cuelgue no se detecta.

### Prueba de rendimiento: Blakzen Bench 2 (27 dic 2026)

Va en Ajustes › Rendimiento. La primera versión (Bench 1, 15 dic, en Ajustes › Sistema) solo daba puntos y no medía la gráfica; sus pruebas se guardan pero no se mezclan. Pendiente: el ranking mundial (servidor en el VPS, envío opcional y anónimo como la encuesta).

- **Puntos y nota.** Los puntos dicen lo que rinde la pieza, no tienen techo ni cambian con los años. La nota, de 0 a 10, la compara con los PCs nuevos de un año: 7 es la gama media y el doble de puntos suma 2. La escala de cada año va en `/usr/share/blakzen/escala-rendimiento.json` y llega con las actualizaciones; al cambiar de año, Ajustes lo explica una vez. Así, dentro de diez años no tendrán todos un 10.
- **Cuello de botella por uso** (Día a día, Juegos, Trabajo pesado). Cada uso tiene unos pesos (`USOS`, estimados): el tiempo de una pieza es su peso entre su velocidad, y el cuello es la que más ahorra al ponerla al nivel del resto. Se avisa desde el 15 %. En Juegos es normal que mande la gráfica, y su peso cambia con la resolución. Se calcula con los puntos, así que la escala no lo mueve. Los consejos salen con lo gratis primero.
- **Uso real** (`bzn-bench analizar`): cada segundo mira qué pieza llega al límite (procesador entero o un solo hilo, gráfica, esperas de disco y de memoria) y guarda un resumen. No necesita root ni envía nada. Se para solo a las seis horas.

- **Fija.** `blakzen-bench` (`packages/blakzen-bench/bench.c`, en C, sin qsort ni memcpy de libc en lo que se mide) hace siempre el mismo trabajo con datos de semilla fija y opciones de compilación fijas (`-O2 -march=x86-64 -mtune=generic -ffp-contract=off`, no las de makepkg). Cada carga tiene una suma de control: si no coincide, el resultado sale «no válido». La gráfica la mide `blakzen-bench-gpu` (`gpu.c`), con los shaders ya compilados en `shaders.h`. Cambiar una carga, su tamaño, las opciones o las referencias es «Bench 3»: no se mezclan.
- **Qué mide (unos 45 s):**
  - procesador con un núcleo (el más rápido, por los Intel con núcleos de dos tipos) y con todos: SHA-256, ordenar, matrices y comprimir (LZ);
  - memoria: lectura, escritura, copia y latencia;
  - gráfica (Vulkan, sin ventana, a 2560 × 1440): una escena con mucha geometría, sombreado, cálculo y ancho de banda de su memoria. Si hay varias se miden todas y cuenta la mejor; la gráfica por software no puntúa;
  - disco: secuencial con O_DIRECT, lectura aleatoria de 4 KiB con muchas a la vez y de una en una, en `~/.cache/blakzen`, sin CoW en Btrfs y con datos que no se comprimen. En el sistema en vivo o con menos de 3 GB libres no se mide y la nota sale «incompleta»;
  - temperatura y frecuencia con todos los núcleos trabajando, para ver si se frena por calor.
- **Referencia.** 1000 puntos = i5-12600K, 32 GB DDR5 en dos canales, NVMe WD_BLACK SN770 y RTX 4070 SUPER (el PC de desarrollo). Cada categoría es la media geométrica de sus pruebas. Está en `REFERENCIA` de `bzn-bench`.
- **Recomendaciones** (`bzn-bench`): se frena por calor, sistema en disco mecánico, un NVMe sin usar en el mismo equipo, SSD SATA, disco casi lleno, poca memoria, memoria en un solo canal, memoria por debajo de su velocidad (XMP/EXPO apagado: la BIOS solo da la velocidad estándar, así que la del kit se saca del número de modelo de Corsair, G.Skill, Kingston, Crucial, TeamGroup y Patriot, con la ruta del ajuste en placas ASUS, MSI, Gigabyte y ASRock), ranuras libres o memoria soldada. También avisa si se pasó con batería o en modo ahorro. Las ranuras salen de las tablas SMBIOS 16 y 17, que solo lee root: «Comprobar» pide permiso con pkexec y lo guarda; no se leen números de serie. Si lo medido no cabe en la velocidad leída (cambió la memoria o se activó XMP), no aconseja con ello y pide volver a leerlas.
- **Diagnóstico por componente** (`diagnostico()` en `bzn-bench`, sin root salvo las ranuras). Lee la configuración y estima lo que daría cada pieza bien configurada (aproximado; no cambia la puntuación):
  - procesador: turbo máximo y frecuencia real con un núcleo y con todos, temperatura, perfil, gobernador y EPP. Avisa del turbo apagado o de no llegar a él;
  - memoria: módulos, ranuras, canales (también «Controller0/1» de las placas Intel con DDR5), velocidad frente a la del kit y ancho de banda medido frente al teórico;
  - disco: enlace PCIe actual frente al que admite el disco, velocidad del puerto SATA, TRIM, espacio y lo que daría en un NVMe sin usar;
  - gráfica: controlador, memoria, carriles PCIe frente a los que admite y Resizable BAR. La velocidad del enlace no se juzga porque baja en reposo;
  - pantalla: hercios actuales frente a los que admite en esa resolución.
- Los resultados se quedan en `~/.local/share/blakzen/rendimiento` (los 20 últimos), con la huella SHA-256 del programa para el ranking. La prueba vive en `Bench.qml` y sigue aunque se cierre Ajustes; al acabar con Ajustes cerrado, avisa con la nota.
- Pruebas automáticas con equipos inventados: `python3 tests/test_bench.py`. Sin probar en equipos reales con gráfica AMD o Intel, con dos gráficas, portátiles ni con disco mecánico.

### Brillo y color de la pantalla (15 dic 2026)

- **Brillo** (`Brightness.qml`), el mismo para el panel rápido, las teclas y Ajustes: la pantalla del portátil por logind; los monitores externos por DDC/CI (`Ddc.qml` y `bzn-ddc`, con `ddcutil`, que trae la regla de udev y carga `i2c-dev`; leer tarda ~1 s y cambiar ~0,4 s, así que se lee al abrir y los cambios se mandan de uno en uno); si no hay ninguno, se oscurece por software.
- **Color** (`ScreenColor.qml`): un shader de Hyprland (`decoration.screen_shader`) con la intensidad (vibrance: aviva los colores apagados y apenas toca los vivos; en negativo quita color hasta el blanco y negro) y, sin DDC/CI ni portátil, brillo y contraste. Se escribe en `~/.config/blakzen/color-a|b.frag` (se alternan porque Hyprland no relee un archivo con el mismo nombre) y lo apunta `hypr.lua`. Con todo neutro no hay shader.
- **De serie, +10 % de intensidad**: `windows.lua` carga `/usr/share/blakzen/hypr/color.frag` (la misma cuenta) hasta que Ajustes escribe el suyo.
- El shader no sale en las capturas (comprobado con `grim`). Cuesta poco, pero en juegos a pantalla completa Hyprland deja de mandar la imagen directa al monitor: para eso y para retocar fotos, intensidad a 0.

### Cada pieza en su proceso (19 dic 2026)

Antes todo el escritorio era un solo proceso de Quickshell: un fallo en la Tienda o en Ajustes cerraba también la barra, los avisos y la pantalla de bloqueo. Ahora va repartido; si una pieza falla, se cierra sola.

- **Escritorio** (`shell.qml`, `qs -c blakzen`): fondo, barra, panel rápido (con los avisos y el calendario), avisos (es el servidor `org.freedesktop.Notifications`), OSD, diálogo de contraseña, captura y grabación, y los servicios que actúan solos (luz nocturna, color, accesibilidad, actualizaciones, copias, energía). Lo vigila `bzn-escritorio`.
- **Siempre abiertos, en su proceso**: la pantalla de bloqueo (`bloqueo.qml`, con el bloqueo antes de dormir) y el menú de inicio (`menu.qml`, para que salga al momento con Super). Los abre el escritorio y también los vigila `bzn-escritorio`.
- **Apps, un proceso cada una y solo mientras están abiertas**: Ajustes, Tienda, Monitor, Calculadora, Instalador, Descomprimir, Bienvenida y Primeros pasos (`ajustes.qml`, `tienda.qml`…). Se abren con `bzn-app open NOMBRE [ARG]` (`scripts/app.sh`): si ya está abierta, la trae delante. Con la ventana cerrada, el proceso sigue hasta que acaba lo que tenga a medias (una actualización, una copia, una instalación de la Tienda, un cambio de pantalla por confirmar).
- **Quién es quién**: `Proc.qml` (`BLAKZEN_PROC`). Los singletons que actúan solos solo lo hacen en el escritorio; en los demás procesos se leen y las órdenes van por ipc (`Proc.call`).
- **`ajustes.json` lo escribe solo el escritorio**. Las apps lo siguen al momento y le mandan lo que cambian (`prefs merge`); si no contesta (se está reabriendo, o es uno de antes de actualizar), la app lo guarda ella misma. El modo y el acento se siguen por los archivos de `bzn-style`; el estado de bloqueo, del menú, los avisos sin ver, el motivo de la contraseña y la lista de actualizaciones, por archivos en `$XDG_RUNTIME_DIR`.
- Atajos directos a cada proceso (Super, Super + L, Super + I, Ctrl + Mayús + Esc); los `hyprland.lua` de antes siguen valiendo porque el escritorio pasa las órdenes viejas a quien toca.
- Tras una actualización, el vigilante ve que su archivo ha cambiado y vuelve a empezar con el nuevo (Bash seguiría con el que leyó al entrar), quedándose con el shell abierto. Los vigilantes de antes de esto no lo hacen: hasta volver a entrar, el menú y el bloqueo no se vigilan (se abren igual al pulsar Super o Super + L).
- **Actualizar el escritorio sin reiniciar**: `blakzen-desktop` ya no está entre los paquetes que piden reinicio (`critical` en `Updates.qml`; tampoco `blakzen-bench` ni `blakzen-keyring`, sí `blakzen-hyprbars`, que va dentro de Hyprland). Se instala en el momento y, al acabar, `bzn-escritorio actualizado` vuelve a abrir el menú, el bloqueo (si la sesión no está bloqueada) y el shell; las apps abiertas siguen y cogen lo nuevo al volver a abrirlas. Si la actualización trae también algo de la lista (el kernel, Hyprland, Qt, Quickshell…), todo se instala al reiniciar, como antes. Probado en la VM: Ajustes abierto no se toca y, con la sesión bloqueada, el bloqueo sigue y se reabre lo demás. Quickshell y Qt siguen pidiendo reinicio hasta probar que las piezas reabiertas van bien con la versión nueva.
- Probado en la VM y en el PC (blakzen-desktop 2026.12.19.1828, con los atajos de antes): cada app abre en su proceso y se cierra al cerrar su ventana; con Ajustes, Tienda y Monitor abiertos, un `kill -SEGV` al escritorio no los toca y la barra vuelve sola; si se cae el bloqueo con la sesión bloqueada, la sesión sigue bloqueada y en un segundo vuelve; el menú y el bloqueo vuelven solos; un solo `hyprsunset` y un solo bloqueo de suspensión aunque Ajustes esté abierto. Sin probar con clics (la VM no los admite): los botones de Ajustes uno a uno. Tampoco en el portátil (suspender con la tapa) ni en el PC.

### Cristal (Ajustes › Apariencia, 26-12-2026)

- Tres niveles, de serie el primero: **Sin cristal** (opaco, como siempre), **Esmerilado** (desenfoque de Hyprland) y **Líquido** (además refracta el canto, con el plugin [hyprglass](https://github.com/hyprnux/hyprglass), BSD-3-Clause, empaquetado como `blakzen-hyprglass`). Transparencia de 0 a 100 (60 de serie) y, si se quiere, también en la barra lateral de Ajustes, Tienda y Monitor; el contenido sigue opaco. Con alto contraste, siempre sin cristal.
- El shell pinta el tinte (`Glass.qml` en las superficies, `WinGlass.qml` en las ventanas, colores en `Theme.qml`) y `windows.lua` pone las reglas (`blakzen.set_glass`; lo elegido, en `~/.config/blakzen/cristal`). Con cristal, el buscador y el menú no llevan velo ni la sombra normal: contarían como superficie.
- La luz del borde es una sola y la dibuja el shell (`GlassRim.qml`): degradado a 145° y, en Líquido, un resplandor interior arriba y abajo. Por eso hyprglass va sin brillo ni bisel propios y Ajustes, Tienda y Monitor no llevan el borde de Hyprland. El tinte es igual en toda la superficie: más tenue en el canto se veía como una sombra. Las casillas sobre el cristal son blancas translúcidas y lo encendido, en acento macizo.
- El buscador y el menú de inicio llevan debajo `GlassLift.qml`: sombra por debajo de 0,1 de opacidad (para no contar como superficie) y, en claro, un contorno fino por fuera. Sin él se perdían sobre una ventana blanca.
- En las ventanas, Líquido usa el desenfoque de Hyprland (Esmerilado): hyprglass procesa la ventana entera y en el portátil (Intel HD 530, 1080p) bajaba de 60 a 30 fps con algo moviéndose detrás.
- El plugin solo se carga con Líquido. Depende de la versión exacta de Hyprland, igual que `blakzen-hyprbars`; si falta, queda el Esmerilado.
