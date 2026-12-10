# Participar en Blakzen

Gracias por querer ayudar. Blakzen es pequeño y joven, así que un buen informe de fallo vale tanto
como una línea de código.

## Informar de un fallo

1. En el equipo con el problema, abre **Ajustes → Sistema → Informe de errores → Crear informe** (o ejecuta
   `bzn-informe`). Se crea un archivo de texto en tu carpeta Documentos. **No se envía nada solo**:
   léelo antes y quita lo que no quieras compartir. Ya va sin tu nombre de usuario, el nombre del
   equipo ni las direcciones MAC.
2. Abre una *issue* en GitHub: qué hacías, qué esperabas, qué pasó y, si puedes, una captura.
   Adjunta el informe.

Los fallos de seguridad no van en una issue pública: mira [SECURITY.md](SECURITY.md).

## Proponer un cambio

- Para algo más grande que un arreglo, abre antes una issue y lo hablamos. Así nadie trabaja en algo
  que choque con los [principios](PLANTEAMIENTO.md) del proyecto.
- Prueba el cambio en la máquina virtual (`tools/vm.py`, ayuda al principio del script). Para el
  shell basta con `tools/vm.py reload`. Si tocas el instalador, las copias o las actualizaciones,
  prueba una instalación completa (`tools/vm.py start --uefi --new-disk`).
- Una *pull request* por tema, con una descripción de qué cambia y cómo lo has probado.

## Estilo

- **Idioma**: la interfaz, los comentarios, los commits y la documentación están en español. Si
  escribes mejor en inglés, adelante: lo traducimos juntos.
- **Commits**: una primera línea que diga qué cambia para quien usa el sistema, en lenguaje llano
  («Barra: icono correcto de las apps…»), y debajo el porqué si no es evidente.
- **Diseño**: una sola voz. Una tipografía, la familia de iconos de `shell/icons`, el color de acento
  de `Theme.qml` y animaciones cortas. Si algo necesita un ajuste para verse bien, mejor cambiar el
  valor por defecto que añadir una opción.
- **Privacidad**: nada sale del equipo del usuario sin que lo haya pedido o aceptado, y sin
  explicarlo en la página de privacidad.

## Licencia

Al contribuir, aceptas publicar tu aportación bajo la licencia del proyecto, GPL-3.0-or-later
([LICENSE](LICENSE)). Si añades arte o fotos de otros, incluye su autor y su licencia, que tiene que
permitir redistribuirlos.
