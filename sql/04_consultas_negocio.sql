-- =====================================================================
-- 04_consultas_negocio.sql
-- Consultas de demostración orientadas a negocio. Cada una responde a
-- una pregunta que se haría la dirección académica de la escuela.
-- Usan las vistas de 03_vistas.sql.
-- =====================================================================


-- ---------------------------------------------------------------------
-- BLOQUE A · Rendimiento académico
-- ---------------------------------------------------------------------

-- Q1. ¿Qué porcentaje de proyectos se aprueba en cada especialidad?
--     Indicador general de calidad de cada bootcamp.
SELECT especialidad,
       COUNT(DISTINCT id_alumno)          AS alumnos,
       COUNT(*)                           AS entregas,
       SUM(es_apto)                       AS aptos,
       ROUND(100.0 * AVG(es_apto), 1)     AS pct_apto
FROM v_resultado
GROUP BY especialidad
ORDER BY pct_apto DESC;

-- Q2. ¿Qué proyecto es el «cuello de botella» de cada especialidad?
--     El de menor tasa de aptos: ahí conviene reforzar contenidos o tutorías.
SELECT especialidad, orden, proyecto,
       ROUND(100.0 * AVG(es_apto), 1) AS pct_apto,
       RANK() OVER (PARTITION BY especialidad ORDER BY AVG(es_apto)) AS ranking_dificultad
FROM v_resultado
GROUP BY especialidad, orden, proyecto
ORDER BY especialidad, orden;

-- Q3. Ranking de clases por tasa de aptos (comparar promociones y campus).
SELECT clase,
       COUNT(DISTINCT id_alumno)      AS alumnos,
       ROUND(100.0 * AVG(es_apto), 1) AS pct_apto,
       RANK() OVER (ORDER BY AVG(es_apto) DESC) AS puesto
FROM v_resultado
GROUP BY clase
ORDER BY puesto;

-- Q4. ¿Mejora o empeora el rendimiento entre promociones de la misma especialidad?
--     Diferencia en puntos frente a la promoción anterior (función LAG).
WITH por_promo AS (
    SELECT especialidad, promo, MIN(fecha_comienzo) AS inicio,
           ROUND(100.0 * AVG(es_apto), 1) AS pct_apto
    FROM v_resultado
    GROUP BY especialidad, promo
)
SELECT especialidad, promo, inicio, pct_apto,
       pct_apto - LAG(pct_apto) OVER (PARTITION BY especialidad ORDER BY inicio) AS variacion_puntos
FROM por_promo
ORDER BY especialidad, inicio;


-- ---------------------------------------------------------------------
-- BLOQUE B · Alumnos: titulación y riesgo
-- ---------------------------------------------------------------------

-- Q5. Alumnos que han superado TODOS los proyectos de su especialidad
--     (candidatos a certificado / bolsa de empleo). División relacional.
SELECT r.alumno, r.email, r.clase
FROM v_resultado r
GROUP BY r.id_alumno, r.alumno, r.email, r.clase, r.especialidad
HAVING SUM(r.es_apto) = (SELECT COUNT(*)
                         FROM proyecto p
                         JOIN especialidad e ON e.id_especialidad = p.id_especialidad
                         WHERE e.codigo = r.especialidad)
ORDER BY r.clase, r.alumno;

-- Q6. Alumnos en riesgo: 2 o más proyectos «No Apto». Lista para tutorías,
--     con los proyectos pendientes en una sola columna.
SELECT alumno, email, clase,
       COUNT(*) FILTER (WHERE es_apto = 0)                                  AS no_aptos,
       STRING_AGG(proyecto, ', ' ORDER BY orden) FILTER (WHERE es_apto = 0) AS pendientes
FROM v_resultado
GROUP BY id_alumno, alumno, email, clase
HAVING COUNT(*) FILTER (WHERE es_apto = 0) >= 2
ORDER BY no_aptos DESC, clase, alumno;

-- Q7. Distribución de alumnos por número de proyectos aptos (0 a 5) en cada
--     especialidad. Responde a «¿cuántos alumnos aprueban 5, 4, 3...?».
WITH aptos_alumno AS (
    SELECT id_alumno, especialidad, SUM(es_apto) AS aptos
    FROM v_resultado
    GROUP BY id_alumno, especialidad
)
SELECT especialidad, aptos AS proyectos_aptos, COUNT(*) AS alumnos,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY especialidad), 1) AS pct_alumnos
FROM aptos_alumno
GROUP BY especialidad, aptos
ORDER BY especialidad, aptos DESC;

-- Q8. ¿En qué proyecto se produce el PRIMER «No Apto» de cada alumno?
--     Detecta en qué punto del temario empiezan las dificultades.
WITH primer_suspenso AS (
    SELECT DISTINCT ON (id_alumno) id_alumno, especialidad, orden, proyecto
    FROM v_resultado
    WHERE es_apto = 0
    ORDER BY id_alumno, orden
)
SELECT especialidad, orden, proyecto, COUNT(*) AS alumnos_que_tropiezan_aqui
FROM primer_suspenso
GROUP BY especialidad, orden, proyecto
ORDER BY especialidad, orden;


-- ---------------------------------------------------------------------
-- BLOQUE C · Equipo docente y operación
-- ---------------------------------------------------------------------

-- Q9. Equipo docente por clase: cuántos TA y LI tiene y ratio alumnos por docente.
--     LEFT JOIN para que salgan también las clases sin alumnos en los CSV.
SELECT vc.clase,
       COUNT(DISTINCT a.id_alumno)                                   AS alumnos,
       COUNT(DISTINCT cd.id_docente) FILTER (WHERE cd.rol = 'TA')   AS ta,
       COUNT(DISTINCT cd.id_docente) FILTER (WHERE cd.rol = 'LI')   AS li,
       ROUND(COUNT(DISTINCT a.id_alumno)::NUMERIC
             / NULLIF(COUNT(DISTINCT cd.id_docente), 0), 1)          AS alumnos_por_docente
FROM v_clase vc
LEFT JOIN alumno        a  ON a.id_clase  = vc.id_clase
LEFT JOIN clase_docente cd ON cd.id_clase = vc.id_clase
GROUP BY vc.id_clase, vc.clase
ORDER BY vc.id_clase;

-- Q10. Clases con datos incompletos: sin alumnos cargados o sin Lead Instructor.
--      Control de calidad para la secretaría antes de cerrar la promoción.
SELECT vc.clase,
       (SELECT COUNT(*) FROM alumno a WHERE a.id_clase = vc.id_clase) AS alumnos,
       EXISTS (SELECT 1 FROM clase_docente cd
               WHERE cd.id_clase = vc.id_clase AND cd.rol = 'LI')      AS tiene_li
FROM v_clase vc
WHERE NOT EXISTS (SELECT 1 FROM alumno a WHERE a.id_clase = vc.id_clase)
   OR NOT EXISTS (SELECT 1 FROM clase_docente cd WHERE cd.id_clase = vc.id_clase AND cd.rol = 'LI')
ORDER BY vc.id_clase;

-- Q11. Matriz clase × proyecto: % de aptos en cada posición del temario.
--      Una tabla dinámica (pivot) con FILTER: de un vistazo se ve qué clase
--      falla en qué proyecto.
SELECT clase,
       ROUND(100.0 * AVG(es_apto) FILTER (WHERE orden = 1), 0) AS p1,
       ROUND(100.0 * AVG(es_apto) FILTER (WHERE orden = 2), 0) AS p2,
       ROUND(100.0 * AVG(es_apto) FILTER (WHERE orden = 3), 0) AS p3,
       ROUND(100.0 * AVG(es_apto) FILTER (WHERE orden = 4), 0) AS p4,
       ROUND(100.0 * AVG(es_apto) FILTER (WHERE orden = 5), 0) AS p5
FROM v_resultado
GROUP BY id_clase, clase
ORDER BY id_clase;
-- (p1…p5 = proyectos en orden del temario: DS → HLF, EDA, BBDD, ML, Deployment;
--  FS → WebDev, FrontEnd, Backend, React, FullStack)

-- Q12. Comparativa por campus: alumnos, docentes y tasa de aptos.
SELECT ca.nombre AS campus,
       (SELECT COUNT(*) FROM alumno a JOIN clase c ON c.id_clase = a.id_clase
        WHERE c.id_campus = ca.id_campus)                              AS alumnos,
       (SELECT COUNT(DISTINCT cd.id_docente) FROM clase_docente cd JOIN clase c ON c.id_clase = cd.id_clase
        WHERE c.id_campus = ca.id_campus)                              AS docentes,
       (SELECT ROUND(100.0 * AVG(es_apto), 1) FROM v_resultado r
        WHERE r.campus = ca.nombre)                                    AS pct_apto
FROM campus ca
ORDER BY alumnos DESC;


-- ---------------------------------------------------------------------
-- BLOQUE D · Integridad de los datos
-- ---------------------------------------------------------------------

-- Q13. Cada alumno debe tener exactamente un resultado por cada proyecto de su
--      especialidad, y ninguno de otra. Si todo está bien, devuelve 0 filas.
SELECT a.id_alumno, a.nombre,
       COUNT(ap.id_proyecto)                                   AS resultados,
       (SELECT COUNT(*) FROM proyecto p WHERE p.id_especialidad = c.id_especialidad) AS esperados,
       COUNT(*) FILTER (WHERE p.id_especialidad <> c.id_especialidad) AS de_otra_especialidad
FROM alumno a
JOIN clase c ON c.id_clase = a.id_clase
LEFT JOIN alumno_proyecto ap ON ap.id_alumno = a.id_alumno
LEFT JOIN proyecto p ON p.id_proyecto = ap.id_proyecto
GROUP BY a.id_alumno, a.nombre, c.id_especialidad
HAVING COUNT(ap.id_proyecto) <> (SELECT COUNT(*) FROM proyecto p WHERE p.id_especialidad = c.id_especialidad)
    OR COUNT(*) FILTER (WHERE p.id_especialidad <> c.id_especialidad) > 0;

-- Q14. Las restricciones protegen los datos: estas órdenes FALLAN a propósito.
--      Descoméntalas de una en una para comprobarlo.
-- INSERT INTO alumno_proyecto VALUES (1, 1, 'Apta');            -- ck_alumno_proyecto_resultado
-- INSERT INTO alumno (nombre, email, id_clase)
--     VALUES ('Duplicado', 'Jafet_Casals@gmail.com', 1);         -- uq_alumno_email
-- INSERT INTO clase_docente VALUES (1, 1, 'XX', 'Presencial');   -- ck_clase_docente_rol
