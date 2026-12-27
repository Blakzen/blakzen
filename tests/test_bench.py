#!/usr/bin/env python3
"""Pruebas de bzn-bench (notas, cuello de botella, consejos, uso real) con equipos inventados.
    python3 tests/test_bench.py
"""
import importlib.machinery, importlib.util, json, os, sys, tempfile, unittest

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.environ["XDG_DATA_HOME"] = tempfile.mkdtemp(prefix="bzn-bench-")
os.environ["BLAKZEN_ESCALA"] = os.path.join(RAIZ, "iso/airootfs/usr/share/blakzen/escala-rendimiento.json")
sys.dont_write_bytecode = True
ruta = os.path.join(RAIZ, "iso/airootfs/usr/local/bin/bzn-bench")
carga = importlib.machinery.SourceFileLoader("bzn_bench", ruta)
b = importlib.util.module_from_spec(importlib.util.spec_from_loader("bzn_bench", carga))
carga.exec_module(b)


def medidas(**f):
    """Las del equipo de referencia, con cada categoría multiplicada por su factor (latencia, dividida)."""
    m = {"valido": True, "ocupado": 2, "variacion": {}, "termica": {}}
    for c, ref in b.REFERENCIA.items():
        k = f.get(c, f.get("cpu", 1) if c.startswith("cpu") else 1)
        if k:
            m[c] = {n: v / k if n == "latencia" else v * k for n, v in ref.items()}
    return m


def equipo(**k):
    return {"procesador": "X", "nucleos": 8, "hilos": 16, "memoria_gb": 32, "grafica": ["G"], "libre_pct": 50, "portatil": False, "cargador": None,
            "perfil": "balanced", "pantalla": [2560, 1440], "disco": {"nombre": "nvme9n1", "modelo": "D", "tipo": "NVMe", "bus": "nvme", "gb": 1000}, "discos": [], **k}


def prueba(eq=None, ram=None, **f):
    m = medidas(**f)
    r = {"bench": 2, "fecha": "2026-12-27T12:00:00", "medidas": m, "puntos": b.puntuar(m), "cargador": None, "perfil": "balanced", "equipo": eq or equipo()}
    comps = [{"clave": c, "nombre": c, "valor": "", "puntos": None, "partes": [], "podria": {}, "datos": []} for c in ("procesador", "memoria", "disco", "grafica")]
    viejos = b.diag_grafica, b.diag_pantallas
    b.diag_grafica, b.diag_pantallas = (lambda *a: []), (lambda *a: None)
    try:
        d = b.diagnostico(r, eq or equipo(), ram)
    finally:
        b.diag_grafica, b.diag_pantallas = viejos
    return r, d, {u["clave"]: u for u in d["usos"]}


def modulos(vel=4000, modelo="CMH32GX5M2E6000C36", mb=16384, n=2):
    return {"maximo_mb": 262144, "ranuras": 4, "modulos": [
        {"ranura": "Controller%d-DIMM0" % i, "banco": "BANK 0", "mb": mb, "tipo": "DDR5", "forma": "DIMM", "velocidad": vel, "configurada": vel, "fabricante": "Corsair", "modelo": modelo} for i in range(n)]}


class Notas(unittest.TestCase):
    def test_referencia_son_mil(self):
        p = b.puntuar(medidas())
        self.assertEqual([p[c]["total"] for c in b.CATS], [1000] * 5)
        self.assertTrue(p["completa"])

    def test_doble_suma_dos(self):
        self.assertEqual((b.nota(1000), b.nota(2000), b.nota(500)), (7.0, 9.0, 5.0))
        self.assertEqual((b.nota(10**9), b.nota(1), b.nota(0)), (10, 0, None))

    def test_puntos_sin_techo(self):
        self.assertEqual(b.puntuar(medidas(disco=50))["disco"]["total"], 50000)

    def test_escala_del_anio(self):
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
            json.dump({"_": "x", "2026": {"cpu1": 1000}, "2027": {"cpu1": 1120}}, f)
        viejo, b.ESCALA = b.ESCALA, f.name
        try:
            self.assertEqual([b.escala_de(a)[0] for a in (2020, 2026, 2027, 2040)], [2026, 2026, 2027, 2027])
            self.assertEqual(b.nota(957, b.escala_de(2027)[1]["cpu1"]), 6.5)
        finally:
            b.ESCALA = viejo

    def test_gama_media_saca_un_siete(self):
        _, esc = b.escala_de(2026)
        for clave, _, _ in b.USOS:
            w = b.pesos(clave)
            self.assertEqual(b.nota_uso(b.calcular_uso({k: esc[k] for k in b.CATS}, w), w, esc), 7.0)

    def test_sin_escala_no_falla(self):
        viejo, b.ESCALA = b.ESCALA, "/no/existe"
        try:
            self.assertEqual(b.escala_de()[1], {})
            self.assertEqual(len(prueba()[2]), 3)
        finally:
            b.ESCALA = viejo


class Cuello(unittest.TestCase):
    def test_equilibrado(self):
        u = prueba()[2]
        self.assertEqual({k: v["cuello"] for k, v in u.items()}, {"dia": "", "juegos": "", "trabajo": ""})
        for v in u.values():
            self.assertAlmostEqual(sum(x["pct"] for x in v["reparto"]), 100, delta=2)

    def test_disco_lento(self):
        u = prueba(disco=0.13)[2]
        self.assertEqual((u["dia"]["cuello"], u["juegos"]["cuello"]), ("disco", ""))
        self.assertGreater(u["dia"]["mejora"], 100)
        self.assertIn("veces más rápido", u["dia"]["texto"])

    def test_procesador_lento_en_trabajo(self):
        self.assertEqual(prueba(cpun=0.4)[2]["trabajo"]["cuello"], "procesador")

    def test_grafica_integrada_solo_frena_juegos(self):
        u = prueba(grafica=0.04)[2]
        self.assertEqual({k: v["cuello"] for k, v in u.items()}, {"dia": "", "juegos": "grafica", "trabajo": ""})

    def test_grafica_potente_con_procesador_flojo(self):
        self.assertEqual(prueba(grafica=3, cpu=0.3)[2]["juegos"]["cuello"], "procesador")

    def test_sin_grafica_no_hay_juegos(self):
        r, d, u = prueba(grafica=0)
        self.assertEqual(sorted(u), ["dia", "trabajo"])
        self.assertFalse(r["puntos"]["completa"])

    def test_la_escala_no_lo_mueve(self):
        p = {k: 1000 for k in b.CATS}; p["disco"] = 300
        a = b.calcular_uso(p, b.pesos("dia"))
        c = b.calcular_uso({k: v * 7 for k, v in p.items()}, b.pesos("dia"))
        self.assertEqual(a["cuello"], c["cuello"]); self.assertAlmostEqual(a["mejora"], c["mejora"])

    def test_resolucion_cambia_el_reparto(self):
        g = [b.pesos("juegos", x)["grafica"] for x in ([1920, 1080], [2560, 1440], [3840, 2160])]
        self.assertEqual(g, sorted(g)); self.assertAlmostEqual(sum(b.pesos("juegos", [3840, 2160]).values()), 1)


class Consejos(unittest.TestCase):
    def test_poca_memoria_frena_aunque_sea_rapida(self):
        u = prueba(equipo(memoria_gb=4))[2]["dia"]
        self.assertEqual((u["cuello"], u["titulo"]), ("memoria", "Falta memoria"))
        self.assertEqual([a["coste"] for a in u["acciones"] if a["coste"] == "cambiar"], [])

    def test_gratis_primero(self):
        eq = equipo(disco={"nombre": "sda", "modelo": "S", "tipo": "SSD", "bus": "sata", "gb": 128}, discos=[{"nombre": "nvme8n1", "modelo": "W", "tipo": "NVMe", "bus": "nvme", "gb": 1000}])
        a = prueba(eq, disco=0.13)[2]["dia"]["acciones"]
        costes = [x["coste"] for x in a]
        self.assertEqual(costes, sorted(costes, key=["gratis", "ampliar", "cambiar"].index))
        self.assertIn("sin usar", a[0]["titulo"])

    def test_portatil_no_manda_cambiar_la_grafica(self):
        t = [x["texto"] for x in prueba(equipo(portatil=True), grafica=0.04)[2]["juegos"]["acciones"] if x["coste"] == "cambiar"]
        self.assertTrue(t and "soldada" in t[0])

    def test_xmp_solo_si_las_ranuras_cuadran(self):
        m = {"memoria": {"lectura": 50, "copia": 55}}
        self.assertFalse(b.ranuras_viejas(modulos(), m, equipo()))
        m["memoria"]["copia"] = 78                             # más de lo que cabe a 4000 MT/s en dos canales
        self.assertTrue(b.ranuras_viejas(modulos(), m, equipo()))
        self.assertTrue(b.ranuras_viejas(modulos(6000), {}, equipo(memoria_gb=64)))
        t = [a["titulo"] for c in prueba(ram=modulos())[1]["componentes"] for a in c["avisos"]]
        self.assertIn("Volver a leer las ranuras de memoria", t); self.assertNotIn("La memoria va más lenta de lo que admite", t)

    def test_xmp_lleva_su_mejora(self):
        d, u = prueba(ram=modulos(), memoria=0.6)[1:]
        a = [x for x in u["dia"]["acciones"] if "más lenta" in x["titulo"]]
        self.assertTrue(a and a[0]["gana"] > 0 and a[0]["coste"] == "gratis")

    def test_ocupado(self):
        m = medidas(); m["ocupado"] = 40
        self.assertIn("El equipo estaba ocupado", [x["titulo"] for x in b.recomendaciones({"medidas": m, "puntos": b.puntuar(m)}, equipo(), None)])


class AntesDespues(unittest.TestCase):
    def test_cambio_de_disco(self):
        v = prueba(equipo(disco={"nombre": "sda", "modelo": "Viejo", "tipo": "SSD", "bus": "sata", "gb": 128}), disco=0.13)[0]
        c = b.comparar(prueba()[0], v, equipo())
        self.assertTrue(c["sube"]); self.assertEqual(c["cambios"], ["Viejo → D"]); self.assertIn("día a día", c["texto"])

    def test_sin_cambios_o_a_peor(self):
        a = prueba()[0]
        self.assertIsNone(b.comparar(a, prueba(disco=1.05)[0], equipo()))
        self.assertFalse(b.comparar(prueba(cpu=0.7)[0], a, equipo())["sube"])

    def test_escala_nueva_avisa_una_vez(self):
        r = prueba()[0]
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
            json.dump({"2025": {k: 1000 for k in b.CATS}, "2026": {k: 1200 for k in b.CATS}}, f)
        viejo, b.ESCALA = b.ESCALA, f.name
        try:
            os.makedirs(b.DATOS, exist_ok=True)
            with open(os.path.join(b.DATOS, "escala-vista"), "w") as g:
                g.write("2025")
            c = b.cambio_escala(r)
            self.assertEqual((c["de"], c["a"]), (2025, 2026))
            self.assertTrue(all(x["ahora"] < x["antes"] for x in c["usos"]))
            b.escala_vista(); self.assertIsNone(b.cambio_escala(r))
        finally:
            b.ESCALA = viejo


class UsoReal(unittest.TestCase):
    def test_resumen(self):
        r = b.resumen_uso([["grafica"]] * 80 + [["procesador"]] * 20, vram=9300, vram_max=12282)
        self.assertEqual((r["pieza"], r["piezas"][0]["pct"], r["piezas"][1]["pct"]), ("grafica", 80, 20))
        self.assertEqual(len(r["piezas"][0]["tramos"]), 48); self.assertIn("queda margen", r["nota"])

    def test_nada_al_limite(self):
        r = b.resumen_uso([[]] * 12, con_grafica=False)
        self.assertEqual(r["pieza"], ""); self.assertEqual(len(r["piezas"]), 3); self.assertEqual(len(r["piezas"][0]["tramos"]), 12)

    def muestra(self, gpu, cpu=30, hilo=50, io=0, espera=0, mem=0):
        class C: pass
        a, z = C(), C()
        a.t, z.t = 0, 1; a.cpu, z.cpu = [0] * 8, [cpu, 0, 0, 100 - cpu, 0, 0, 0, 0]
        a.io, z.io = 0, io * 10; a.psi, z.psi = {"io": 0, "memory": 0}, {"io": espera * 1e4, "memory": mem * 1e4}
        return b.muestra(a, z, {"1": 0}, {"1": hilo * os.sysconf("SC_CLK_TCK") / 100}, gpu)[1]

    def test_limites(self):
        self.assertEqual(self.muestra(97, hilo=100), ["grafica"])
        self.assertEqual(self.muestra(60, hilo=99), ["procesador"])
        self.assertEqual(self.muestra(None, cpu=98), ["procesador"])
        self.assertEqual(self.muestra(5, io=100), [])
        self.assertEqual(self.muestra(5, io=100, espera=60), ["disco"])
        self.assertEqual(self.muestra(5, mem=30), ["memoria"])


if __name__ == "__main__":
    unittest.main()
