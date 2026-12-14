# Zangetsu TYBW — la barra alterna de Tsuka

Diseño (Lyra, aprobado por Ovi 11-22/23): `/mnt/Compartido/Nero/diseno-fable/barra-evolucion/final-tybw/`
(ESPEC.md, PALETA-TRABAJO.md, boceto.html). Capturas: `final-tybw/capturas-linux/`.

## Archivos
- `Tybw.qml` — la barra (misma interfaz que Bar/Tsuka para BarWrapper). Hoja grande (mango, guarda, ranura con
  lunas, especial, modos, ventana/lector, vigías) y hoja corta (hora, fecha, marcas, luna del menú). XENEON (< 600 de
  alto) = solo la hoja corta; STREAM (< 1300) = mango de 56 px y celdas 32/28/24.
- `forma.js` — los trazados de la maqueta (geo, formaGrande, formaRanura, formaBisel, puntaCorta, mangoCorto 61°…).
- `Lunas.qml` — lunas de escritorio (motor de `bar/components/workspaces/fable/EscritoriosLunas.qml`, radio 12.5,
  variantes `fases` y `eclipse`). Canvas que se pinta solo durante el cambio (0.24 s).
- `Ico.qml` — íconos de `Espada.ico` + capa.
- `services/TybwConf.qml` — qué espada lleva cada monitor, turno, velo de la ranura (luz del fondo medida con ffmpeg
  una vez por fondo), IPC `tybw`.
- `services/TybwObra.qml` — QUIÉN trabaja: `tail -F $XDG_RUNTIME_DIR/rollo/neritos.jsonl` (el mismo archivo de las
  neritos del Rollo; el Rollo no cambia) con la regla de `ui/neritos.js`. Lyra = modelo Fable; nerito = otro.
- `modules/bar/BarWrapper.qml` — carga `Tybw` o `Tsuka` según `TybwConf.espadaDe(monitor)`; al turnar retira la que
  está (Tsuka como en pantalla completa) y carga la otra. Clic medio arriba de Tsuka = turnar.

## Ajustes (`~/.config/caelestia/tsuka.json`, en vivo)
| clave | valores |
|---|---|
| `barra` | `"tsuka"` (o ausente) · `"tybw"` · `"turno"` |
| `turno` | `"fondo"` (cada fondo recuerda su espada en `espadaPorFondo`) · `"dia"` · `"mano"` |
| `espada` | la de los fondos sin entrada (por omisión `"tsuka"`) |
| `tybwLunas` | `"fases"` (por omisión) · `"eclipse"` |
| `tybwFilo` | `false` = bisel siempre en acero |
| `tybwCampanada` | `false` = sin Getsuga a la hora en punto |
| `tybwDestello` | `"todos"` = destello/lenguas de trabajo en todos los monitores (por omisión solo en el que habla) |

Turnar a mano: clic en el mango de Zangetsu, clic medio arriba de Tsuka, o `qs -c caelestia ipc call tybw turnar`
(monitor con foco). Estado: `qs -c caelestia ipc call tybw estado`.
Volver a Tsuka siempre: `"barra": "tsuka"` (o quitar la clave). Con `"activa": false` manda la barra de siempre.

## Rendimiento (lo aprendido en el banco)
- Todo lo que se mueve mucho (color del bisel, respiración, destello, lenguas, rayo, Getsuga, chispa, latido de
  alertas/urgente/grabación) vive en la ventanita `tybw-filo` (56 × alto, sin entrada, capa Top) y lo mueve UN Timer.
  Cada paso que toca la ventana de los drawers (monitor entero) cuesta ≈ 4 % por barra a 15 pasos/s; en la ventanita
  ≈ 3–4 % a 20 pasos/s por el destello.
- Cambiar `y` por cuadro era caro (≈ 2 % por barra más): todo lo que se mueve usa `Translate`.
- Destello y lenguas: solo en el monitor que habla (foco), 20 pasos/s; los demás monitores muestran el color quieto.
- Alertas y urgente laten 30 s (8 pasos/s) y se quedan fijos. Pausa: modo trabajo, 3 min inactivo, pantalla completa.
- Banco (4 salidas): reposo 0.03–0.13 %; trabaja 3.8 %; turnando 3 ≈ 3.4 %; escucha (respira en 4) 3.7 %;
  alerta latiendo 4.2 % (30 s); fin de trabajo (fundido + Getsuga + chispa, solo en el monitor que habla) ≈ 0.23
  núcleo·s una vez. Tsuka en el mismo banco: reposo ≈ 19 % (hoja viva).
