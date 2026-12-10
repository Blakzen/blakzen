# Seguridad

Si encuentras un fallo de seguridad en Blakzen, **no abras una issue pública**. Avísanos en privado:

- Con el aviso privado de GitHub: pestaña **Security → Report a vulnerability** de este repositorio.
- O por correo a **seguridad@blakzen.com**.

Cuéntanos qué has encontrado, cómo reproducirlo y qué versión usas (`bzn-informe` lo recoge).
Respondemos en cuanto podamos, arreglamos el fallo y publicamos el aviso con tu nombre si quieres
aparecer.

## Qué cubre

- Lo que hace Blakzen: el shell, los comandos `bzn-*`, el instalador, las copias del sistema, las
  actualizaciones y los paquetes del repositorio `[blakzen]`.
- La firma del repositorio y de las ISOs. La huella de la clave de firma se publicará en
  [blakzen.com](https://blakzen.com) y viaja en el paquete `blakzen-keyring`.

Los fallos de los programas de terceros (el kernel, Hyprland, Firefox…) van a sus proyectos. Si
afectan a Blakzen de una forma especial, avísanos igualmente.
