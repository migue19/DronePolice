# Logo de Ciudadano Vigilante

Escudo con red: tres vecinos conectados dentro de un escudo. Aprobado el 28-nov-2026.
La app no está ligada a ningún municipio; no agregar escudos ni nombres de gobiernos.

## Archivos
| Archivo | Uso |
|---|---|
| `simbolo.svg` / `simbolo-blanco.svg` | Sólo el escudo (icono, avatar, favicon) |
| `logo-horizontal.svg` / `-blanco.svg` | Logo principal: escudo + nombre en dos líneas |
| `logo-vertical.svg` / `-blanco.svg` | Escudo arriba y nombre centrado debajo |
| `logo-horizontal.png` / `-blanco.png` | PNG de 1200 px para documentos y redes |
| `icono-1024.png` | Icono para la App Store |

El texto de los SVG está convertido a curvas: no necesitan la fuente instalada.

## Color
| Nombre | Hex | Uso |
|---|---|---|
| Marino | `#1C2B4A` | Color principal, fondo del icono |
| Acero | `#4F6D96` | Secundario, final del degradado del login |
| Niebla | `#E8ECF2` | Fondo claro |
| Alerta | `#D7322A` | Sólo botón de pánico y alertas |

Tipografía: Public Sans (OFL). «Ciudadano» en ExtraBold 800, «Vigilante» en Medium 500.

## Regenerar
Todo sale de `generar.swift`, que también escribe el icono de la app (claro, oscuro y tintado), el logo del login
(`img_main_logo`) y el de la pantalla de arranque (`launch`) en `DronePolice/Assets.xcassets`.

```bash
swift marca/ciudadano-vigilante/generar.swift /ruta/a/PublicSans[wght].ttf
```

La fuente se descarga de https://github.com/google/fonts/tree/main/ofl/publicsans
