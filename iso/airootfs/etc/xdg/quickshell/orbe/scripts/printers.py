#!/usr/bin/env python3
"""Impresoras para Ajustes, en JSON: las que CUPS conoce y las que anuncian en la red (IPP
Everywhere, AirPrint y las USB modernas con ipp-usb), que se usan sin instalar controladores.

[{ name, info, model, location, state: idle|busy|stopped, reason, default, fixed, jobs }]
  fixed: cola guardada en el equipo (se puede quitar); si no, CUPS la crea al imprimir.
"""
import json
import os
import shlex
import subprocess

ENV = dict(os.environ, LC_ALL="C")


def run(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, env=ENV, timeout=8).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def options(name):
    out = {}
    for tok in shlex.split(run("lpoptions", "-p", name)):
        k, _, v = tok.partition("=")
        out[k] = v
    return out


default = ""
for line in run("lpstat", "-d").splitlines():
    if ":" in line and line.startswith("system default destination"):
        default = line.split(":", 1)[1].strip()

fixed = set()
for line in run("lpstat", "-v").splitlines():
    if line.startswith("device for ") and ":" in line:
        fixed.add(line[len("device for "):].split(":", 1)[0])

jobs = {}
for line in run("lpstat", "-o").splitlines():
    # «Impresora-123  usuario  1024  fecha»: la cola es lo que va antes del último guion
    job = line.split(None, 1)[0] if line.strip() else ""
    if "-" in job:
        q = job.rsplit("-", 1)[0]
        jobs[q] = jobs.get(q, 0) + 1

printers = []
for name in dict.fromkeys(l.strip() for l in run("lpstat", "-e").splitlines() if l.strip()):
    o = options(name)
    st = o.get("printer-state", "3")
    reason = o.get("printer-state-reasons", "none")
    printers.append({
        "name": name,
        "info": o.get("printer-info") or name.replace("_", " "),
        "model": o.get("printer-make-and-model", ""),
        "location": o.get("printer-location", ""),
        "state": {"4": "busy", "5": "stopped"}.get(st, "idle"),
        "reason": "" if reason in ("none", "") else reason.split(",")[0],
        "default": name == default,
        # las que CUPS crea al imprimir en una de la red son temporales: no se «quitan»
        "fixed": name in fixed and o.get("printer-is-temporary") != "true",
        "jobs": jobs.get(name, 0),
    })

# la predeterminada primero; después, por nombre
printers.sort(key=lambda p: (not p["default"], p["info"].lower()))
print(json.dumps(printers, ensure_ascii=False))
