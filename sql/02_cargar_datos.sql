-- =====================================================================
-- 02_cargar_datos.sql
-- Pasa los datos de las tablas de staging (copia directa de los CSV,
-- sin normalizar) al modelo relacional. Ningún dato se escribe a mano:
-- todo sale de los CSV con INSERT ... SELECT.
-- ---------------------------------------------------------------------
-- Requisito: haber cargado antes las tablas staging.matricula y
-- staging.claustro (lo hace scripts/cargar_datos.py).
--
-- Es idempotente: vacía el modelo y lo vuelve a llenar, así que se puede
-- ejecutar tantas veces como haga falta (por ejemplo, al llegar un CSV
-- nuevo) sin duplicar nada. Todo va en una transacción: si un paso
-- falla, no se queda nada a medias.
-- =====================================================================

BEGIN;

TRUNCATE alumno_proyecto, clase_docente, alumno, proyecto, docente, clase,
         especialidad, promo, campus RESTART IDENTITY CASCADE;

-- 1. Catálogos -------------------------------------------------------
INSERT INTO especialidad (codigo, nombre)
SELECT DISTINCT especialidad,
       CASE especialidad WHEN 'DS' THEN 'Data Science'
                         WHEN 'FS' THEN 'Full Stack'
                         ELSE especialidad END
FROM (SELECT especialidad FROM staging.matricula
      UNION
      SELECT vertical FROM staging.claustro) AS e
ORDER BY 1;

-- La fecha de comienzo solo viene en los CSV de alumnos.
INSERT INTO promo (nombre, fecha_comienzo)
SELECT DISTINCT promocion, TO_DATE(fecha_comienzo, 'DD/MM/YYYY')
FROM staging.matricula
ORDER BY 2;

INSERT INTO campus (nombre)
SELECT nombre
FROM (SELECT campus AS nombre FROM staging.matricula
      UNION
      SELECT campus FROM staging.claustro) AS c
ORDER BY 1;

-- 2. Clases: combinaciones especialidad + promo + campus que aparecen en
--    los alumnos O en el claustro. Así no se pierde ningún docente aunque
--    su clase todavía no tenga alumnos en los CSV.
INSERT INTO clase (id_especialidad, id_promo, id_campus)
SELECT e.id_especialidad, p.id_promo, ca.id_campus
FROM (SELECT especialidad, promocion, campus FROM staging.matricula
      UNION
      SELECT vertical, promocion, campus FROM staging.claustro) AS k
JOIN especialidad e ON e.codigo = k.especialidad
JOIN promo        p ON p.nombre = k.promocion
JOIN campus      ca ON ca.nombre = k.campus
ORDER BY e.id_especialidad, p.fecha_comienzo, ca.nombre;

-- 3. Proyectos de cada especialidad, en el orden del temario --------
INSERT INTO proyecto (nombre, orden, id_especialidad)
SELECT DISTINCT m.proyecto, m.orden, e.id_especialidad
FROM staging.matricula m
JOIN especialidad e ON e.codigo = m.especialidad
ORDER BY e.id_especialidad, m.orden;

-- 4. Alumnos: una fila por alumno (en staging hay una por proyecto).
--    Los id_alumno siguen el orden en que aparecen en los CSV.
INSERT INTO alumno (nombre, email, id_clase)
SELECT nombre, email, id_clase
FROM (SELECT DISTINCT ON (m.email) m.nombre, m.email, cl.id_clase, m.fila
      FROM staging.matricula m
      JOIN especialidad e ON e.codigo = m.especialidad
      JOIN promo        p ON p.nombre = m.promocion
      JOIN campus      ca ON ca.nombre = m.campus
      JOIN clase       cl ON (cl.id_especialidad, cl.id_promo, cl.id_campus)
                           = (e.id_especialidad, p.id_promo, ca.id_campus)
      ORDER BY m.email, m.fila) AS a
ORDER BY fila;

-- 5. Resultados de cada alumno en cada proyecto --------------------
INSERT INTO alumno_proyecto (id_alumno, id_proyecto, resultado)
SELECT a.id_alumno, pr.id_proyecto, m.resultado
FROM staging.matricula m
JOIN alumno       a ON a.email = m.email
JOIN especialidad e ON e.codigo = m.especialidad
JOIN proyecto    pr ON pr.id_especialidad = e.id_especialidad AND pr.nombre = m.proyecto;

-- 6. Docentes y su asignación a clases ------------------------------
INSERT INTO docente (nombre)
SELECT nombre FROM staging.claustro ORDER BY fila;

INSERT INTO clase_docente (id_clase, id_docente, rol, modalidad)
SELECT cl.id_clase, d.id_docente, c.rol, c.modalidad
FROM staging.claustro c
JOIN docente      d ON d.nombre = c.nombre
JOIN especialidad e ON e.codigo = c.vertical
JOIN promo        p ON p.nombre = c.promocion
JOIN campus      ca ON ca.nombre = c.campus
JOIN clase       cl ON (cl.id_especialidad, cl.id_promo, cl.id_campus) = (e.id_especialidad, p.id_promo, ca.id_campus);

COMMIT;

-- Comprobación rápida: filas por tabla
SELECT 'especialidad' AS tabla, COUNT(*) AS filas FROM especialidad
UNION ALL SELECT 'promo', COUNT(*) FROM promo
UNION ALL SELECT 'campus', COUNT(*) FROM campus
UNION ALL SELECT 'clase', COUNT(*) FROM clase
UNION ALL SELECT 'proyecto', COUNT(*) FROM proyecto
UNION ALL SELECT 'alumno', COUNT(*) FROM alumno
UNION ALL SELECT 'alumno_proyecto', COUNT(*) FROM alumno_proyecto
UNION ALL SELECT 'docente', COUNT(*) FROM docente
UNION ALL SELECT 'clase_docente', COUNT(*) FROM clase_docente;
