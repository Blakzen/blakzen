# Blakzen OS

Un escritorio tranquilo sobre Arch Linux. Del encendido al apagado, todo habla el mismo lenguaje
visual: el arranque, el inicio de sesión, la barra, las apps y los ajustes.

![Inicio de sesión de Blakzen](capturas/blakzen-inicio-sesion.png)

> **Estado: en desarrollo. Última versión: 2026.12.13, con la interfaz nueva (la primera salió el 10 de diciembre de 2026).** Se
> instala y funciona en equipos reales, y un Blakzen instalado recibe las actualizaciones del
> escritorio desde el repositorio firmado de `dl.blakzen.com`. Es joven, así que mejor pruébalo
> antes desde el USB. La ISO, su firma y cómo comprobarla están en
> [Releases](https://github.com/Blakzen/blakzen/releases) y en [blakzen.com](https://blakzen.com).
> La hoja de ruta está en [PLANTEAMIENTO.md](PLANTEAMIENTO.md).

## Qué es

- **Arch Linux** como base, siempre al día, con un **repositorio propio firmado** que va un paso por
  detrás para probar antes de publicar.
- **Hyprland** (Wayland) como compositor y un **shell propio en Quickshell**: barra, lanzador,
  notificaciones, panel rápido, ajustes, instalador e inicio de sesión.
- **Copias del sistema con Btrfs** antes de cada actualización, para volver atrás desde Ajustes.
- **Accesibilidad** de serie: texto más grande, alto contraste, lupa y lector de pantalla.
- **Sin telemetría.** Lo que se mide y lo que se pregunta se explicará en la página de privacidad de
  [blakzen.com](https://blakzen.com) antes de la primera versión.

## Principios

1. **Una sola voz**: una tipografía, una familia de iconos y un color de acento.
2. **El contenido manda**: el cromo de las ventanas es una línea fina.
3. **Teclado primero**: todo se alcanza desde el lanzador.
4. **Calma**: fondo casi negro, mucho aire y animaciones cortas.
5. **Sin configuración obligatoria**: sale bonito de fábrica.

## Capturas

| | |
| --- | --- |
| ![Bienvenida en el USB](capturas/blakzen-bienvenida-usb.png) | ![Primer inicio](capturas/blakzen-primer-inicio.png) |
| ![Ajustes, Apariencia](capturas/blakzen-ajustes-apariencia.png) | ![Inicio de sesión](capturas/blakzen-inicio-sesion.png) |

## Construir la ISO

Hace falta Linux con **Docker** (archiso solo funciona sobre Arch, así que se ejecuta en un
contenedor) y, para probarla, **QEMU** con OVMF.

```bash
./build.sh            # paquetes propios (packages/) + ISO en out/
./run.sh --uefi       # la arranca en una ventana de QEMU
```

`tools/vm.py` arranca la ISO sin ventana y permite ejecutar órdenes dentro, sacar capturas y
recargar el shell desde `shell/` sin reconstruir nada. La ayuda está al principio del script.

## Dónde está cada cosa

| Qué | Dónde |
| --- | --- |
| Perfil de archiso (paquetes, arranque, configuración) | `iso/` |
| Shell (QML) | `iso/airootfs/etc/xdg/quickshell/blakzen/`, enlazado como `shell/` |
| Comandos del sistema (`bzn-install`, `bzn-instantanea`…) | `iso/airootfs/usr/local/bin/` |
| Paquetes propios | `packages/` (`blakzen-desktop`, `blakzen-keyring`, `blakzen-hyprbars`, `blakzen-hyprglass`, `quickshell`) |
| Generadores de fondos, iconos, logo y temas | `tools/` |
| Poner al día los paquetes de Arch | [ACTUALIZAR.md](ACTUALIZAR.md), `tools/revisar-arch.sh`, `tools/aprobar-arch.sh` |
| Firma y publicación del repositorio | `distribucion.conf`, `tools/crear-clave.sh`, `tools/publicar.sh` |
| Web ([blakzen.com](https://blakzen.com)) | repositorio aparte |
| Decisiones, fases y lo pendiente | `PLANTEAMIENTO.md` |

## Licencias

- El código y el arte propio (fondos abstractos, iconos, logo y sonidos) se publican bajo
  **GPL-3.0-or-later** ([LICENSE](LICENSE)).
- Las **fotos de naturaleza** son de Wikimedia Commons y conservan su licencia (CC0, CC BY o
  CC BY-SA). Sus autores están en
  [CREDITOS.txt](iso/airootfs/usr/share/backgrounds/blakzen/naturaleza/CREDITOS.txt) y en Ajustes →
  Apariencia.
- Las reglas de permisos de los **mandos de juego** son de Valve
  ([steam-devices](https://github.com/ValveSoftware/steam-devices)), con licencia MIT.
- Los programas de terceros (Arch Linux, Hyprland, Quickshell, Firefox…) conservan las suyas.
  Blakzen está **basado en Arch Linux**, pero no es un proyecto de Arch Linux.

## Participar

Las ideas, los fallos y las mejoras son bienvenidos: [CONTRIBUTING.md](CONTRIBUTING.md). Para un
fallo de seguridad, [SECURITY.md](SECURITY.md). En este proyecto se aplica el
[código de conducta](CODE_OF_CONDUCT.md).

---

Hecho por [SecuryBlack](https://securyblack.com).
