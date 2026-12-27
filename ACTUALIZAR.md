# Poner al día los paquetes de Arch

Los equipos con Blakzen no siguen a Arch Linux al día: reciben la copia de
[archive.archlinux.org](https://archive.archlinux.org/repos/) de la **fecha aprobada**
(`BLAKZEN_ARCH_FECHA` en `distribucion.conf`, y la misma en el `Caddyfile` de `Blakzen/repo`). El
porqué está en [PLANTEAMIENTO.md](PLANTEAMIENTO.md), «Arch en la fecha probada».

Publicar un `blakzen-desktop` nuevo (`tools/desplegar.sh`) **no** actualiza Firefox, el kernel, Mesa ni
systemd. Eso solo llega al aprobar una fecha.

## La regla

- Se mira **cada semana**.
- Nunca pasan **más de 14 días** sin aprobar una fecha nueva.
- Un fallo grave en **Firefox, el kernel, systemd, OpenSSL, OpenSSH, sudo o polkit** se aprueba **en el
  momento**, sin esperar a la semana. Con prisa se acorta la espera, no las pruebas.

## 1. Mirar

```bash
tools/revisar-arch.sh
```

Dice la fecha aprobada, los días que lleva, la última copia y qué cambia en los paquetes vigilados.
Solo lee. `tools/desplegar.sh` lo ejecuta al empezar y avisa si se han pasado los 14 días.

Además hay que leer:

- Las [noticias de Arch](https://archlinux.org/news/) desde la fecha aprobada, por si algo pide un paso
  manual. Si la web no abre, están también en la lista
  [arch-announce](https://lists.archlinux.org/archives/list/arch-announce@lists.archlinux.org/).
- Los avisos de [Firefox](https://www.mozilla.org/security/advisories/) y las notas de la versión si
  cambia systemd (los cambios incompatibles van al principio).

`security.archlinux.org` no sirve para esto: está sin mantener.

La copia de cada día sale hacia el mediodía. Si la de hoy no existe, se usa la de ayer.

## 2. Comprobar sin aprobar

```bash
echo n | tools/aprobar-arch.sh AAAA/MM/DD
```

Instala los paquetes de Blakzen sobre esa fecha en un contenedor y comprueba que casan. No cambia nada.

**Si ha cambiado Hyprland o Qt**, dirá qué recompilar:

1. Hyprland: subir `_hyprland` y `_commit` en los `PKGBUILD` de `packages/blakzen-hyprbars` y
   `packages/blakzen-hyprglass`. Qt: recompilar `quickshell`.
2. `BLAKZEN_ARCH_FECHA=AAAA/MM/DD tools/build-repo.sh PAQUETE`
3. `tools/publicar.sh` (firma; pide la frase de paso de la clave).
4. Repetir la comprobación.

Si solo cambia el último número (`0.57.2-4` → `0.57.2-5`), Arch ha vuelto a empaquetar la misma versión
y no debería hacer falta recompilar. La comprobación y la VM lo confirman.

## 3. Probar un equipo que se actualiza

El contenedor no ve si el sistema arranca. En la VM (`tools/vm.py`), instalar una ISO con la fecha vieja
(`./build.sh` borra la anterior de `out/`: no ejecutarlo antes) y, ya en el sistema instalado:

1. En `/etc/pacman.d/blakzen-arch`, cambiar `Server` por
   `https://archive.archlinux.org/repos/AAAA/MM/DD/$repo/os/$arch`.
2. `bzn-actualizaciones reiniciar` y reiniciar.
3. Comprobar que:
   - arranca y deja iniciar sesión;
   - `systemctl --failed` sale vacío y `bzn-energia` está en marcha;
   - `hyprctl plugin list` enseña hyprbars;
   - Firefox abre en la versión nueva;
   - se puede volver atrás: `bzn-instantanea lista`, `bzn-instantanea volver NOMBRE` y reiniciar.

Al volver atrás, Firefox avisa de que el perfil es de una versión más nueva y pide crear otro. Es una
protección suya: `/home` no entra en las copias. Al actualizar de nuevo, el perfil de siempre vuelve a abrir.

La VM no puede probar las gráficas de verdad, la suspensión ni los lectores de huellas: eso, en un
equipo real en cuanto se apruebe.

## 4. Aprobar

Llega a todos los equipos en cuanto se sube.

```bash
tools/aprobar-arch.sh AAAA/MM/DD
```

Cambia la fecha en los dos repositorios, hace los dos commits y pregunta si sube `Blakzen/repo`. El del
sistema se sube aparte (`git push`). Si pregunta por paquetes distintos en `publicar/repo`, hay que mirar
cuáles son antes de contestar. Al cabo de un par de minutos:

```bash
curl https://dl.blakzen.com/arch/fecha
```

Tiene que dar la fecha nueva. La ISO publicada sigue instalando los paquetes con los que se construyó
hasta la primera actualización: si la diferencia es grande, conviene sacar otra.
