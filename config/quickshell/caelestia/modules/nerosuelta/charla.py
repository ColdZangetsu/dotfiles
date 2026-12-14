#!/usr/bin/env python3
# «Nero suelta» S15 «te estoy hablando» (Opus 2026-11-22). Vigila los transcripts de Claude Code de la terminal
# (~/.claude/projects/<proyecto>/<sesión>.jsonl, solo el nivel de arriba: los subagentes viven en <sesión>/subagents/ y
# no cuentan) con inotify, SIN sondeo, y escribe a stdout una línea cuando cambia:
#   "1 <segundos desde la respuesta> <hora unix de la respuesta>"  -> la última respuesta de Nero (end_turn) PIDE que Ovi
#                                      conteste (11-23: pregunta, opciones, AskUserQuestion, «dime»…) y lleva >= ESPERA s
#                                      sin que escriba (el QML la cancela si Ovi ya enfocó el Rollo después: «ya lo vio»)
#   "0"                                -> ya escribió (en cualquier sesión), Nero volvió a trabajar, o pasó TOPE
# Ovi escribió = entrada "user" con texto propio (no tool_result, no <task-notification>/<system-reminder>/isMeta),
# entrypoint "cli". Se ignoran proyectos -tmp-* (sesiones internas de Rollo/agentes).
# Uso: charla.py [ESPERA=150] [TOPE=900]   (lo lanza modules/nerosuelta/NeroSuelta.qml con Process)
import os, sys, json, time, ctypes, struct, select
from datetime import datetime

ESPERA = float(sys.argv[1]) if len(sys.argv) > 1 else 150
TOPE = float(sys.argv[2]) if len(sys.argv) > 2 else 900
RAIZ = os.path.expanduser('~/.claude/projects')

libc = ctypes.CDLL('libc.so.6', use_errno=True)
libc.prctl(1, 15)  # PR_SET_PDEATHSIG = SIGTERM: si el shell muere (qs kill), este vigía también
if os.getppid() == 1:
    sys.exit(0)
IN_MODIFY, IN_CREATE, IN_MOVED_TO, IN_ISDIR = 0x2, 0x100, 0x80, 0x40000000
fd = libc.inotify_init1(0o4000)  # IN_NONBLOCK
if fd < 0:
    print('0', flush=True); sys.exit(1)
vigilados = {}

def vigila(d):
    wd = libc.inotify_add_watch(fd, d.encode(), IN_MODIFY | IN_CREATE | IN_MOVED_TO)
    if wd >= 0:
        vigilados[wd] = d

def cuenta(d):
    return not os.path.basename(d).startswith('-tmp-')

# por archivo: offset leído, y su último hecho relevante: ('nero', ts) | ('trabaja', ts) | ('ovi', ts)
estado = {}
ultimo_ovi = 0.0

def ts(d):
    try:
        return datetime.fromisoformat(d['timestamp'].replace('Z', '+00:00')).timestamp()
    except Exception:
        return time.time()

def es_de_ovi(d):
    if d.get('isMeta') or d.get('isSidechain'):
        return False
    c = (d.get('message') or {}).get('content')
    if isinstance(c, list):
        if any(x.get('type') == 'tool_result' for x in c if isinstance(x, dict)):
            return False
        c = ' '.join(x.get('text', '') for x in c if isinstance(x, dict) and x.get('type') == 'text')
    if not isinstance(c, str) or not c.strip():
        return False
    c = c.lstrip()
    return not (c.startswith('<task-notification') or c.startswith('<system-reminder') or c.startswith('<local-command')
                or c.startswith('Caveat:'))

# 11-23 (Ovi): solo avisa si la respuesta le pide contestar: termina en pregunta, ofrece opciones o pide decisión
import re
_PIDE = re.compile(r'(\?\s*[*_`)"»]*\s*$)|(¿[^?]{0,200}\?)|\b(dime|dímelo|me dices|avísame|elige|escoge|prefieres|quieres que|le damos|lo hago|procedo|confirma|confirmas|qué opinas|cuál)\b', re.I)
def pide_respuesta(txt, herramientas):
    if 'AskUserQuestion' in herramientas:
        return True
    cola = txt.strip()[-500:]
    return bool(cola) and bool(_PIDE.search(cola))

def lee(ruta, desde_final=False):
    global ultimo_ovi
    e = estado.setdefault(ruta, {'off': 0, 'hecho': None, 'txt': '', 'tools': set()})
    try:
        tam = os.path.getsize(ruta)
        if tam < e['off']:
            e['off'] = 0
        if desde_final and e['off'] == 0:
            e['off'] = max(0, tam - 400_000)
        with open(ruta, 'rb') as f:
            f.seek(e['off'])
            datos = f.read()
    except OSError:
        return
    corte = datos.rfind(b'\n')
    if corte < 0:
        return
    e['off'] += corte + 1
    for linea in datos[:corte].split(b'\n'):
        try:
            d = json.loads(linea)
        except Exception:
            continue
        t = d.get('type')
        if t not in ('user', 'assistant') or d.get('entrypoint', 'cli') != 'cli' or d.get('isSidechain'):
            continue
        if t == 'user':
            if es_de_ovi(d):
                e['hecho'] = ('ovi', ts(d)); ultimo_ovi = max(ultimo_ovi, ts(d))
            else:
                e['hecho'] = ('trabaja', ts(d))
            e['txt'] = ''; e['tools'] = set()
        else:
            m = d.get('message') or {}
            for x in m.get('content') or []:
                if isinstance(x, dict) and x.get('type') == 'text':
                    e['txt'] = (e['txt'] + '\n' + x.get('text', ''))[-2000:]
                elif isinstance(x, dict) and x.get('type') == 'tool_use':
                    e['tools'].add(x.get('name', ''))
            sr = m.get('stop_reason')
            if sr == 'end_turn':
                e['hecho'] = ('nero', ts(d)) if pide_respuesta(e['txt'], e['tools']) else ('dicho', ts(d))
            else:
                e['hecho'] = ('trabaja', ts(d))

def calcula():
    """(esperando, segundos, próximo despertar en s o None)"""
    ahora = time.time()
    cand = [h[1] for e in estado.values() if (h := e['hecho']) and h[0] == 'nero' and h[1] > ultimo_ovi]
    if not cand:
        return False, 0, None
    a = max(cand); dt = ahora - a
    if dt < ESPERA:
        return False, 0, ESPERA - dt
    if dt < TOPE:
        return a, dt, TOPE - dt
    return False, 0, None

# arranque: proyectos y sus .jsonl tocados en la última media hora
vigila(RAIZ)
for p in os.listdir(RAIZ):
    d = os.path.join(RAIZ, p)
    if os.path.isdir(d) and cuenta(d):
        vigila(d)
        for f in os.listdir(d):
            r = os.path.join(d, f)
            if f.endswith('.jsonl') and time.time() - os.path.getmtime(r) < 1800:
                lee(r, desde_final=True)

dicho = None
while True:
    esp, dt, prox = calcula()
    if esp != dicho:
        print(f'1 {int(dt)} {int(esp)}' if esp else '0', flush=True)
        dicho = esp
    r, _, _ = select.select([fd], [], [], None if prox is None else max(0.5, prox + 0.5))
    if not r:
        continue
    try:
        buf = os.read(fd, 65536)
    except BlockingIOError:
        continue
    i = 0
    while i + 16 <= len(buf):
        wd, mask, _, ln = struct.unpack_from('iIII', buf, i)
        nombre = buf[i + 16:i + 16 + ln].rstrip(b'\0').decode(errors='replace'); i += 16 + ln
        base = vigilados.get(wd)
        if not base:
            continue
        ruta = os.path.join(base, nombre)
        if base == RAIZ:
            if mask & IN_ISDIR and cuenta(ruta):
                vigila(ruta)
        elif nombre.endswith('.jsonl') and not mask & IN_ISDIR:
            lee(ruta)
