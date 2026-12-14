# Degradados de «Nero recargada» pintados una vez (port de nero-juega.js: fondo radial del hueco y luz encima).
# En QML no hay degradado radial barato en un Rectangle; así solo cambia la opacidad (titila) de una imagen.
# Correr: python3 hacer-luz.py (escribe aquí mismo).
import numpy as np
from PIL import Image
import os
AQUI = os.path.dirname(os.path.abspath(__file__))
# ventana (x, y, w, h) en px de la placa; lado; luzAbajo; negro de la luz
V = {
    "lg":   ((4, 14, 48, 51), 1, False, .34, 1),
    "asus": ((4, 14, 48, 51), 1, True, .34, 1),
    "st":   ((4, 14, 48, 51), 1, False, .12, 0),
    "xe":   ((6, 12, 77, 54), -1, False, .34, 1),
}
def guarda(a, nombre, K):
    Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(AQUI, f"{nombre}@{K}x.png"))
for v, ((x, y, w, h), lado, abajo, negro, cian) in V.items():
    for K in (1, 2):
        W, H = w * K, h * K
        px = (np.arange(W) + .5) / K + x
        py = (np.arange(H) + .5) / K + y
        X, Y = np.meshgrid(px, py)
        # fondo: radial desde el lado del juego, alfa .20 -> 0 en w*.9
        gx = x + w if lado > 0 else x
        gy = y + h if abajo else y + h * .45
        d = np.hypot(X - gx, Y - gy) / (w * .9)
        a = np.clip(1 - d, 0, 1) * .20 * cian
        rgba = np.zeros((H, W, 4)); rgba[..., 0] = 120 / 255; rgba[..., 1] = 225 / 255; rgba[..., 2] = 1; rgba[..., 3] = a
        guarda(rgba, f"fondo-{v}", K)
        # luz encima: lineal; 0 cian .13 · .45 nada · 1 negro
        if abajo:
            p0, p1 = np.array([x + w, y + h]), np.array([x, y])
        else:
            p0, p1 = (np.array([x + w, 0]), np.array([x, 0])) if lado > 0 else (np.array([x, 0]), np.array([x + w, 0]))
        dv = p1 - p0
        t = np.clip(((X - p0[0]) * dv[0] + (Y - p0[1]) * dv[1]) / (dv @ dv), 0, 1)
        ac = np.where(t < .45, .13 * (1 - t / .45), 0) * cian
        rgba[..., 3] = ac
        guarda(rgba, f"luz-{v}", K)
        an = np.where(t > .45, negro * (t - .45) / .55, 0)
        neg = np.zeros((H, W, 4)); neg[..., 3] = an
        guarda(neg, f"sombra-{v}", K)
# 11-21 Nero música: resplandor violeta del boceto (radial al centro, rgba(120,100,190,.2) -> 0 en w*.7); sin luz ni sombra
for v, ((x, y, w, h), *_ ) in {"lg": V["lg"], "asus": V["asus"], "xe": V["xe"]}.items():
    for K in (1, 2):
        W, H = w * K, h * K
        X, Y = np.meshgrid((np.arange(W) + .5) / K + x, (np.arange(H) + .5) / K + y)
        d = np.hypot(X - (x + w / 2), Y - (y + h * .5)) / (w * .7)
        rgba = np.zeros((H, W, 4)); rgba[..., 0] = 120 / 255; rgba[..., 1] = 100 / 255; rgba[..., 2] = 190 / 255
        rgba[..., 3] = np.clip(1 - d, 0, 1) * .2
        guarda(rgba, f"fondo-mu-{v}", K)
print("listo")
