"""
Ejecuta las consultas de sql/04_consultas_negocio.sql y guarda su salida en
docs/resultados_consultas.md (tablas Markdown que GitHub muestra bien).

Cómo se usa (desde la carpeta principal del repositorio, con la base de datos ya cargada):
    python scripts/generar_resultados.py
"""
import os
import re
import sys

import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.exc import DBAPIError

load_dotenv(".env")
url = os.getenv("DATABASE_URL")
if not url:
    sys.exit("Falta DATABASE_URL. Copia .env.example como .env y rellénalo.")
engine = create_engine(url)

with open("sql/04_consultas_negocio.sql", encoding="utf-8") as f:
    sql = f.read()

# Separo el archivo en bloques: uno por consulta (cada una empieza con «-- Q1.», «-- Q2.»...)
bloques = re.split(r"\n(?=-- Q\d+\.)", sql)[1:]

salida = ["# Resultados de las consultas de negocio", "",
          "Salida real de [`sql/04_consultas_negocio.sql`](../sql/04_consultas_negocio.sql) "
          "con los datos de `data/`. Se regenera con `python scripts/generar_resultados.py`.", ""]

for bloque in bloques:
    lineas = bloque.split("\n")
    cabecera, cuerpo = [], []
    for linea in lineas:
        if linea.startswith("--") and not cuerpo:
            cabecera.append(linea[2:].strip())
        else:
            cuerpo.append(linea)
    codigo = "\n".join(cuerpo).split("\n-- ----")[0].strip()
    titulo = cabecera[0]
    resto = []
    for c in cabecera[1:]:                      # el título puede seguir en la línea siguiente
        if c.startswith(("INSERT", "VALUES")) or not c:
            resto.append(c)
        elif not resto and not titulo.rstrip().endswith((".", "?")):
            titulo += " " + c
        else:
            resto.append(c)
    salida += ["## " + titulo, ""]

    if not codigo:                              # Q14: órdenes comentadas que deben fallar
        ordenes = re.findall(r"(INSERT INTO[^;]+;)", bloque.replace("--     ", " ").replace("-- ", ""))
        salida += ["Cada orden se ejecuta en una transacción que se deshace. El error lo lanza la restricción indicada:", ""]
        for orden in ordenes:
            orden = " ".join(orden.split())
            try:
                with engine.begin() as conn:
                    conn.exec_driver_sql(orden)
                    raise RuntimeError("no ha fallado")
            except DBAPIError as err:
                msg = str(err.orig).strip().split("\n")[0]
            salida += ["```sql", orden, "```", "> `" + msg + "`", ""]
        continue

    explicacion = [r for r in resto if r]
    if explicacion:
        salida += [" ".join(explicacion), ""]
    salida += ["```sql", codigo, "```", ""]
    with engine.connect() as conn:
        df = pd.read_sql(text(codigo.rstrip(";")), conn)
    salida += [df.to_markdown(index=False) if len(df) else "_0 filas: no hay incoherencias._", ""]

with open("docs/resultados_consultas.md", "w", encoding="utf-8") as f:
    f.write("\n".join(salida))
print("Guardado docs/resultados_consultas.md (" + str(len(bloques)) + " consultas)")
