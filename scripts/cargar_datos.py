"""
Carga automática de los CSV en PostgreSQL (Supabase, Render, Docker o local).

Qué hace:
  1. Si se ejecuta con --crear, crea las tablas (sql/01_crear_tablas.sql) y las vistas (sql/03_vistas.sql).
  2. Lee los CSV de data/, pasa las columnas Proyecto_* a filas (melt) y los sube a dos tablas
     de paso: staging.matricula y staging.claustro.
  3. Ejecuta sql/02_cargar_datos.sql, que reparte esos datos en las tablas del modelo.

Cómo se usa (desde la carpeta principal del repositorio):
    python scripts/cargar_datos.py --crear      # la primera vez: crea las tablas y carga los datos
    python scripts/cargar_datos.py              # para volver a cargar (no duplica datos)

La conexión se lee de la variable DATABASE_URL del archivo .env (ver .env.example).
Las contraseñas nunca se escriben en el código.
"""
import os
import sys
import glob

import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text


def leer_matriculas():
    """Une los CSV clase_*.csv y pasa las columnas Proyecto_* a filas (una fila por alumno y proyecto)."""
    partes = []
    for archivo in sorted(glob.glob("data/clase_*.csv")):
        df = pd.read_csv(archivo, sep=";")

        # Las columnas de proyectos, en el orden en que aparecen
        proyectos = []
        for columna in df.columns:
            if columna.startswith("Proyecto_"):
                proyectos.append(columna)

        # La especialidad no viene en el CSV: la deduzco de sus proyectos (HLF solo existe en Data Science)
        if "Proyecto_HLF" in proyectos:
            especialidad = "DS"
        else:
            especialidad = "FS"

        largo = df.melt(id_vars=["Nombre", "Email", "Promoción", "Fecha_comienzo", "Campus"],
                        value_vars=proyectos, var_name="proyecto", value_name="resultado")

        # Posición de cada proyecto en el bootcamp (1 = el primero)
        orden = {}
        for posicion in range(len(proyectos)):
            orden[proyectos[posicion]] = posicion + 1
        largo["orden"] = largo["proyecto"].map(orden)

        largo["proyecto"] = largo["proyecto"].str.replace("Proyecto_", "")
        largo["proyecto"] = largo["proyecto"].replace({"FullSatck": "FullStack"})   # corrijo la errata del CSV
        largo["especialidad"] = especialidad
        partes.append(largo)

    matricula = pd.concat(partes, ignore_index=True)
    matricula = matricula.rename(columns={"Nombre": "nombre", "Email": "email", "Promoción": "promocion",
                                          "Fecha_comienzo": "fecha_comienzo", "Campus": "campus"})

    # Número de cada alumno según el orden en que aparece en los CSV (así los id salen siempre iguales)
    emails = matricula["email"].unique()
    numero = {}
    for posicion in range(len(emails)):
        numero[emails[posicion]] = posicion + 1
    matricula["fila"] = matricula["email"].map(numero)

    # Quito espacios sobrantes al principio y al final del texto
    for columna in ["nombre", "email", "promocion", "campus", "resultado"]:
        matricula[columna] = matricula[columna].str.strip()

    return matricula[["fila", "nombre", "email", "promocion", "fecha_comienzo", "campus",
                      "especialidad", "proyecto", "orden", "resultado"]]


def leer_claustro():
    """Lee el CSV del claustro y deja los nombres de columna en minúscula."""
    claustro = pd.read_csv("data/claustro.csv", sep=";")
    claustro.columns = claustro.columns.str.lower()          # Nombre -> nombre ...
    claustro.insert(0, "fila", range(1, len(claustro) + 1))
    for columna in claustro.columns:
        if claustro[columna].dtype == object:
            claustro[columna] = claustro[columna].str.strip()
    return claustro


def ejecutar_sql(conexion, archivo):
    """Ejecuta todas las órdenes de un archivo .sql."""
    print("  -> ejecutando", archivo)
    with open(archivo, encoding="utf-8") as f:
        sql = f.read()
    # Uso el cursor del driver para que los % de los LIKE se envíen tal cual
    cursor = conexion.connection.cursor()
    cursor.execute(sql)
    cursor.close()


# ---------- Programa principal ----------
crear = "--crear" in sys.argv          # True si se ha escrito --crear al ejecutar el script

load_dotenv(".env")
url = os.getenv("DATABASE_URL")
if not url:
    sys.exit("Falta DATABASE_URL. Copia .env.example como .env y rellénalo.")
engine = create_engine(url)

matricula = leer_matriculas()
claustro = leer_claustro()
print("CSV leídos:", matricula["email"].nunique(), "alumnos,", len(matricula), "resultados de proyecto,",
      len(claustro), "docentes")

with engine.begin() as conexion:        # todo en una sola transacción: si algo falla, no se guarda nada
    if crear:
        ejecutar_sql(conexion, "sql/01_crear_tablas.sql")
    conexion.execute(text("CREATE SCHEMA IF NOT EXISTS staging"))
    matricula.to_sql("matricula", conexion, schema="staging", if_exists="replace", index=False)
    claustro.to_sql("claustro", conexion, schema="staging", if_exists="replace", index=False)
    print("  -> staging.matricula y staging.claustro cargadas")
    ejecutar_sql(conexion, "sql/02_cargar_datos.sql")
    if crear:
        ejecutar_sql(conexion, "sql/03_vistas.sql")

# Compruebo cuántas filas tiene cada tabla
consulta = """
SELECT 'alumno' AS tabla, COUNT(*) AS filas FROM alumno
UNION ALL SELECT 'alumno_proyecto', COUNT(*) FROM alumno_proyecto
UNION ALL SELECT 'clase', COUNT(*) FROM clase
UNION ALL SELECT 'docente', COUNT(*) FROM docente
UNION ALL SELECT 'clase_docente', COUNT(*) FROM clase_docente
"""
with engine.connect() as conexion:
    resumen = pd.read_sql(text(consulta), conexion)
print("Carga terminada:")
print(resumen.to_string(index=False))
