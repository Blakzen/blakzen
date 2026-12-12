# Concepto de interfaz (diciembre de 2026)

El diseño del que sale la interfaz actual de Blakzen: 14 dibujos que comparan cómo era cada
pantalla con la propuesta, con una nota por fila que explica cada cambio (`canvas.json`).

| Archivo | Qué recoge |
|---|---|
| `Main`, `Claro` | El escritorio a 2560 × 1440, en oscuro y en claro |
| `Barra`, `Panel`, `Lanzador`, `Ajustes` | Barra, panel rápido, lanzador y ventana de Ajustes |
| `Inicio`, `Bloqueo`, `Acceso` | Inicio de sesión, bloqueo y los estados del campo de contraseña |
| `Sistema` | Menú de apagado, diálogo de contraseña, avisos e indicador de volumen |
| `PrimerUso` | Bienvenida del USB, instalador y primer inicio |
| `Tienda`, `Monitor` | Las dos apps propias grandes |
| `Ventanas` | Mosaico al arrastrar, calculadora y grabación de pantalla |

Son las fuentes de un lienzo de diseño: las imágenes (`/_blob/…`) viven en el lienzo y aquí no se
ven. Sirven de referencia de medidas, colores y textos. `mock/escritorio.html` es el diseño
original, de cuando el sistema se llamaba Orbe.
