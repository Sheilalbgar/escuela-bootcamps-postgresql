# Proyecto BBDD · Escuela de bootcamps

Base de datos relacional en **PostgreSQL** (alojada en **Supabase**) creada a partir de los datos sin normalizar de los alumnos y el claustro de una escuela de bootcamps de **Data Science** y **Full Stack**.

Los CSV originales se cargan **automáticamente** en un modelo normalizado en 3FN, con restricciones que protegen la calidad del dato y consultas de negocio que responden a preguntas de la dirección académica.

## Contenido

| Entregable | Fichero |
|---|---|
| Diagrama entidad-relación | [docs/img/diagrama_ER.png](docs/img/diagrama_ER.png) · [editable](docs/diagramas/diagrama_ER.drawio) |
| Diagrama del modelo lógico | [docs/img/modelo_logico.png](docs/img/modelo_logico.png) · [editable](docs/diagramas/modelo_logico.drawio) |
| Script de creación de tablas | [sql/01_crear_tablas.sql](sql/01_crear_tablas.sql) |
| Script de carga de datos | [sql/02_cargar_datos.sql](sql/02_cargar_datos.sql) + [scripts/cargar_datos.py](scripts/cargar_datos.py) |
| Vistas | [sql/03_vistas.sql](sql/03_vistas.sql) |
| Consultas de negocio | [sql/04_consultas_negocio.sql](sql/04_consultas_negocio.sql) · [resultados](docs/resultados_consultas.md) |

## Estructura del repositorio

```
escuela-bootcamps-postgresql/
├── data/                         CSV originales (separador ;)
│   ├── clase_1.csv … clase_4.csv   52 alumnos y el resultado de sus 5 proyectos
│   └── claustro.csv                10 docentes con rol, vertical, promo, campus y modalidad
├── sql/
│   ├── 01_crear_tablas.sql       tablas, claves, UNIQUE, CHECK e índices
│   ├── 02_cargar_datos.sql       staging -> modelo relacional (INSERT ... SELECT)
│   ├── 03_vistas.sql             v_clase, v_resultado, v_equipo_docente
│   └── 04_consultas_negocio.sql  14 consultas numeradas y comentadas
├── scripts/
│   ├── cargar_datos.py           lee los CSV, los sube a staging y ejecuta el SQL
│   └── generar_resultados.py     guarda la salida de las consultas en docs/
├── notebooks/
│   └── exploracion_csv.ipynb     primer análisis de los CSV con pandas
├── docs/
│   ├── img/                      diagramas en PNG
│   ├── diagramas/                diagramas editables (draw.io)
│   └── resultados_consultas.md   salida de las 14 consultas
├── docker-compose.yml            PostgreSQL local con Docker (opcional)
├── requirements.txt
├── .env.example                  plantilla de la conexión (sin contraseñas)
└── .gitignore
```

## Modelo de datos

### Diagrama entidad-relación

![Diagrama entidad-relación](docs/img/diagrama_ER.png)

### Modelo lógico

![Modelo lógico](docs/img/modelo_logico.png)

**9 tablas** normalizadas en 3FN:

| Tipo | Tablas |
|---|---|
| Catálogos | `especialidad`, `promo`, `campus` |
| Entidades | `clase` (especialidad + promo + campus), `proyecto`, `alumno`, `docente` |
| Tablas puente N:M | `alumno_proyecto` (alumno × proyecto → `resultado`) · `clase_docente` (clase × docente → `rol`, `modalidad`) |

### Convenciones de nombres

- `snake_case` y nombres en **singular** (`alumno`, no `alumnos`).
- Clave primaria `id_<tabla>`, con `GENERATED ALWAYS AS IDENTITY`.
- **Tablas puente:** se nombran con las dos entidades que unen, en orden alfabético: `alumno_proyecto` y `clase_docente`. Es la convención habitual en la industria: el nombre ya dice qué relaciona.
- Restricciones con nombre (`pk_`, `fk_`, `uq_`, `ck_`), así los mensajes de error indican qué regla se ha incumplido.

### Normalización

- **1FN:** las columnas `Proyecto_*` de los CSV pasan a ser filas de `alumno_proyecto`, un valor por celda.
- **2FN:** en las tablas con clave compuesta, cada dato depende de la clave completa. `resultado` depende del alumno **y** del proyecto; `rol` y `modalidad`, del docente **y** de la clase.
- **3FN:** sin dependencias transitivas. `fecha_comienzo` depende de la promoción, no del alumno, así que se guarda una vez en `promo` y el alumno solo guarda `id_clase`.

### Integridad de los datos

| Regla | Restricción |
|---|---|
| Un alumno no se puede matricular dos veces | `UNIQUE (email)` en `alumno` |
| El email tiene formato válido | `CHECK (email LIKE '_%@_%._%')` |
| El resultado solo puede ser Apto o No Apto | `CHECK (resultado IN ('Apto','No Apto'))` |
| Rol y modalidad cerrados | `CHECK (rol IN ('TA','LI'))`, `CHECK (modalidad IN ('Presencial','Online'))` |
| No hay dos clases iguales | `UNIQUE (id_especialidad, id_promo, id_campus)` |
| No hay proyectos repetidos ni dos en la misma posición | `UNIQUE (id_especialidad, nombre)`, `UNIQUE (id_especialidad, orden)` |
| Catálogos sin duplicados | `UNIQUE` en `especialidad`, `campus` y `(nombre, fecha_comienzo)` de `promo` |

Además, se crean índices sobre las claves foráneas más usadas en los JOIN, porque PostgreSQL no las indexa automáticamente.

## Carga automática de los datos

No hay ningún dato escrito a mano. La carga va en dos pasos:

1. `scripts/cargar_datos.py` lee los CSV con pandas, deduce la especialidad de cada fichero por sus proyectos, pasa las columnas `Proyecto_*` a filas (`melt`), corrige la errata `FullSatck` y sube todo a dos tablas de **staging** (`staging.matricula` y `staging.claustro`).
2. `sql/02_cargar_datos.sql` reparte esos datos en el modelo con `INSERT ... SELECT DISTINCT`, dentro de una transacción.

La carga es **idempotente**: se puede repetir las veces que haga falta (por ejemplo, al llegar una promoción nueva) y nunca duplica datos.

> **Hallazgo en los datos.** Dos docentes del claustro (Rosalva Ayuso, FS · Septiembre · Valencia, y Angélica Corral, FS · Febrero · Madrid) imparten clases que no tienen alumnos en los CSV. Si las clases se crearan solo a partir de los alumnos, esos dos docentes se perderían. Por eso las clases se crean a partir de alumnos **y** claustro. La consulta Q10 las señala para que secretaría complete los datos.

## Cómo crear la base de datos

### Requisitos

- Python 3.10 o superior.
- Un servidor PostgreSQL: Supabase (recomendado), Render o Docker en local.

### Pasos

```bash
# 1. Clonar el repositorio (URL del botón verde «Code» de GitHub) y entrar en la carpeta
git clone https://github.com/Sheilalbgar/escuela-bootcamps-postgresql.git
cd escuela-bootcamps-postgresql

# 2. Entorno virtual e instalación de librerías
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # macOS / Linux
pip install -r requirements.txt

# 3. Configurar la conexión
copy .env.example .env          # Windows  (macOS/Linux: cp .env.example .env)
#    y pegar en DATABASE_URL la cadena de conexión

# 4. Crear tablas, cargar los CSV y crear las vistas
python scripts/cargar_datos.py --crear
```

Salida esperada:

```
CSV leídos: 52 alumnos, 260 resultados de proyecto, 10 docentes
  -> ejecutando sql/01_crear_tablas.sql
  -> staging.matricula y staging.claustro cargadas
  -> ejecutando sql/02_cargar_datos.sql
  -> ejecutando sql/03_vistas.sql
Carga terminada:
          tabla  filas
         alumno     52
alumno_proyecto    260
          clase      6
        docente     10
  clase_docente     10
```

Después, abre `sql/04_consultas_negocio.sql` en el **SQL Editor** de Supabase, en pgAdmin o en DBeaver y ejecuta las consultas.

### Dónde está la cadena de conexión

- **Supabase:** botón **Connect** → **Session pooler** (funciona en redes IPv4; la conexión directa es solo IPv6). Cambia `postgresql://` por `postgresql+psycopg2://` y añade `?sslmode=require`.
- **Render:** en la base de datos, **External Database URL**.
- **Docker local:** `docker compose up -d` arranca PostgreSQL con la contraseña `123456` y la base de datos `bootcamp`.

> ⚠️ Las credenciales van en el fichero `.env`, que está en `.gitignore` y **nunca se sube** al repositorio.

## Consultas de negocio

[sql/04_consultas_negocio.sql](sql/04_consultas_negocio.sql) contiene 14 consultas numeradas y comentadas, agrupadas por la pregunta de negocio a la que responden. La salida completa está en [docs/resultados_consultas.md](docs/resultados_consultas.md).

| Bloque | Consultas |
|---|---|
| A · Rendimiento académico | Q1 % de aptos por especialidad · Q2 proyecto cuello de botella · Q3 ranking de clases · Q4 evolución entre promociones |
| B · Titulación y riesgo | Q5 alumnos con todo aprobado · Q6 alumnos en riesgo (≥ 2 No Apto) · Q7 distribución de aptos · Q8 primer proyecto suspendido |
| C · Equipo docente | Q9 ratio alumnos/docente · Q10 clases con datos incompletos · Q11 matriz clase × proyecto · Q12 comparativa por campus |
| D · Integridad | Q13 control de calidad · Q14 restricciones en acción |

Técnicas SQL que se usan: JOIN de varias tablas, `LEFT JOIN`, subconsultas, `WITH` (CTE), vistas, `GROUP BY` + `HAVING`, `FILTER`, `STRING_AGG`, `DISTINCT ON` y funciones de ventana (`RANK`, `LAG`, `SUM() OVER`).

### Lo que dicen los datos

- Data Science tiene un **76,0 %** de proyectos aptos y Full Stack un **65,9 %**.
- El proyecto más difícil es **EDA** en Data Science (56 % de aptos) y **WebDev** en Full Stack (59,3 %). Son también los proyectos donde más alumnos tropiezan por primera vez (Q8): conviene reforzar esos módulos.
- **11 alumnos** han aprobado los 5 proyectos y **22** tienen 2 o más proyectos No Apto.
- Las promociones de febrero rinden peor que las de septiembre: −13,3 puntos en DS y −5,5 en FS.
- La clase **DS · Febrero 2024 · Madrid** tiene 10 alumnos y **ningún docente** asignado en el claustro (Q9 y Q10).

## Escalabilidad

Todo lo que puede crecer es un **dato**, no una columna. Un campus, una especialidad, una promoción, un proyecto o un docente nuevos se añaden con un `INSERT`, sin cambiar la estructura:

```sql
INSERT INTO campus (nombre) VALUES ('Bilbao');
```

Y una promoción nueva llega como un CSV más en `data/`: basta con volver a ejecutar `python scripts/cargar_datos.py`.

## Tecnologías

PostgreSQL · Supabase · Python (pandas, SQLAlchemy) · pgAdmin 4 · draw.io · Docker

## In short (English)

**Escuela de bootcamps** is a group project: a relational **PostgreSQL** database (hosted on Supabase, or locally with Docker) built from the unnormalised CSV files of a Data Science and Full Stack bootcamp school (52 students, 260 project results, 10 teachers).

- **Data model:** 9 tables in third normal form, with named constraints (primary and foreign keys, `UNIQUE`, `CHECK`) and indexes on the most used joins.
- **Automated, idempotent load:** Python (pandas, SQLAlchemy) reshapes the CSV files into staging tables, and SQL `INSERT ... SELECT` fills the model inside one transaction. No data is typed by hand, and the load can be repeated without duplicates.
- **14 business queries** (joins, CTEs, views, window functions) answer the academic team's questions: Data Science has **76.0%** passed projects versus **65.9%** in Full Stack, EDA and WebDev are the bottleneck projects, 22 students have 2 or more failed projects, and one class has no teacher assigned.

To build it: set `DATABASE_URL` in `.env` and run `python scripts/cargar_datos.py --crear`.

## Equipo

Proyecto realizado en grupo durante el bootcamp de Data Science:

- **Sheila Albarrán García** · [LinkedIn](https://www.linkedin.com/in/sheila-albarr%C3%A1n-garc%C3%ADa-77a861345/) · [GitHub](https://github.com/Sheilalbgar)
- **Yousra Ben-Messoud**
- **Isaías Martín Calderón Gutiérrez**
- **Maxima Adelaida Milano Angevine**
- **Arman Partovifar**
