# Resultados de las consultas de negocio

Salida real de [`sql/04_consultas_negocio.sql`](../sql/04_consultas_negocio.sql) con los datos de `data/`. Se regenera con `python scripts/generar_resultados.py`.

## Q1. ¿Qué porcentaje de proyectos se aprueba en cada especialidad?

Indicador general de calidad de cada bootcamp.

```sql
SELECT especialidad,
       COUNT(DISTINCT id_alumno)          AS alumnos,
       COUNT(*)                           AS entregas,
       SUM(es_apto)                       AS aptos,
       ROUND(100.0 * AVG(es_apto), 1)     AS pct_apto
FROM v_resultado
GROUP BY especialidad
ORDER BY pct_apto DESC;
```

| especialidad   |   alumnos |   entregas |   aptos |   pct_apto |
|:---------------|----------:|-----------:|--------:|-----------:|
| DS             |        25 |        125 |      95 |       76   |
| FS             |        27 |        135 |      89 |       65.9 |

## Q2. ¿Qué proyecto es el «cuello de botella» de cada especialidad?

El de menor tasa de aptos: ahí conviene reforzar contenidos o tutorías.

```sql
SELECT especialidad, orden, proyecto,
       ROUND(100.0 * AVG(es_apto), 1) AS pct_apto,
       RANK() OVER (PARTITION BY especialidad ORDER BY AVG(es_apto)) AS ranking_dificultad
FROM v_resultado
GROUP BY especialidad, orden, proyecto
ORDER BY especialidad, orden;
```

| especialidad   |   orden | proyecto   |   pct_apto |   ranking_dificultad |
|:---------------|--------:|:-----------|-----------:|---------------------:|
| DS             |       1 | HLF        |       76   |                    3 |
| DS             |       2 | EDA        |       56   |                    1 |
| DS             |       3 | BBDD       |       72   |                    2 |
| DS             |       4 | ML         |       88   |                    4 |
| DS             |       5 | Deployment |       88   |                    4 |
| FS             |       1 | WebDev     |       59.3 |                    1 |
| FS             |       2 | FrontEnd   |       63   |                    2 |
| FS             |       3 | Backend    |       63   |                    2 |
| FS             |       4 | React      |       70.4 |                    4 |
| FS             |       5 | FullStack  |       74.1 |                    5 |

## Q3. Ranking de clases por tasa de aptos (comparar promociones y campus).

```sql
SELECT clase,
       COUNT(DISTINCT id_alumno)      AS alumnos,
       ROUND(100.0 * AVG(es_apto), 1) AS pct_apto,
       RANK() OVER (ORDER BY AVG(es_apto) DESC) AS puesto
FROM v_resultado
GROUP BY clase
ORDER BY puesto;
```

| clase                         |   alumnos |   pct_apto |   puesto |
|:------------------------------|----------:|-----------:|---------:|
| DS · Septiembre 2023 · Madrid |        15 |       81.3 |        1 |
| FS · Septiembre 2023 · Madrid |        14 |       68.6 |        2 |
| DS · Febrero 2024 · Madrid    |        10 |       68   |        3 |
| FS · Febrero 2024 · Valencia  |        13 |       63.1 |        4 |

## Q4. ¿Mejora o empeora el rendimiento entre promociones de la misma especialidad?

Diferencia en puntos frente a la promoción anterior (función LAG).

```sql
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
```

| especialidad   | promo      | inicio     |   pct_apto |   variacion_puntos |
|:---------------|:-----------|:-----------|-----------:|-------------------:|
| DS             | Septiembre | 2023-09-18 |       81.3 |              nan   |
| DS             | Febrero    | 2024-02-12 |       68   |              -13.3 |
| FS             | Septiembre | 2023-09-18 |       68.6 |              nan   |
| FS             | Febrero    | 2024-02-12 |       63.1 |               -5.5 |

## Q5. Alumnos que han superado TODOS los proyectos de su especialidad (candidatos a certificado / bolsa de empleo). División relacional.

```sql
SELECT r.alumno, r.email, r.clase
FROM v_resultado r
GROUP BY r.id_alumno, r.alumno, r.email, r.clase, r.especialidad
HAVING SUM(r.es_apto) = (SELECT COUNT(*)
                         FROM proyecto p
                         JOIN especialidad e ON e.id_especialidad = p.id_especialidad
                         WHERE e.codigo = r.especialidad)
ORDER BY r.clase, r.alumno;
```

| alumno            | email                       | clase                         |
|:------------------|:----------------------------|:------------------------------|
| Haydée Figueroa   | Haydée_Figueroa@gmail.com   | DS · Febrero 2024 · Madrid    |
| Rosalina Llanos   | Rosalina_Llanos@gmail.com   | DS · Febrero 2024 · Madrid    |
| Anita Heredia     | Anita_Heredia@gmail.com     | DS · Septiembre 2023 · Madrid |
| Daniela Falcó     | Daniela_Falcó@gmail.com     | DS · Septiembre 2023 · Madrid |
| Eli Casas         | Eli_Casas@gmail.com         | DS · Septiembre 2023 · Madrid |
| Leoncio Tena      | Leoncio_Tena@gmail.com      | DS · Septiembre 2023 · Madrid |
| Ernesto Uriarte   | Ernesto_Uriarte@gmail.com   | FS · Febrero 2024 · Valencia  |
| Ricarda Tovar     | Ricarda_Tovar@gmail.com     | FS · Febrero 2024 · Valencia  |
| Teresa Laguna     | Teresa_Laguna@gmail.com     | FS · Febrero 2024 · Valencia  |
| Herberto Figueras | Herberto_Figueras@gmail.com | FS · Septiembre 2023 · Madrid |
| Loida Arellano    | Loida_Arellano@gmail.com    | FS · Septiembre 2023 · Madrid |

## Q6. Alumnos en riesgo: 2 o más proyectos «No Apto». Lista para tutorías, con los proyectos pendientes en una sola columna.

```sql
SELECT alumno, email, clase,
       COUNT(*) FILTER (WHERE es_apto = 0)                                  AS no_aptos,
       STRING_AGG(proyecto, ', ' ORDER BY orden) FILTER (WHERE es_apto = 0) AS pendientes
FROM v_resultado
GROUP BY id_alumno, alumno, email, clase
HAVING COUNT(*) FILTER (WHERE es_apto = 0) >= 2
ORDER BY no_aptos DESC, clase, alumno;
```

| alumno              | email                         | clase                         |   no_aptos | pendientes                           |
|:--------------------|:------------------------------|:------------------------------|-----------:|:-------------------------------------|
| Daniel Rosselló     | Daniel_Rosselló@gmail.com     | FS · Febrero 2024 · Valencia  |          4 | WebDev, FrontEnd, React, FullStack   |
| Marino Castilla     | Marino_Castilla@gmail.com     | FS · Febrero 2024 · Valencia  |          4 | WebDev, FrontEnd, React, FullStack   |
| Julie Ferrer        | Julie_Ferrer@gmail.com        | FS · Septiembre 2023 · Madrid |          4 | WebDev, FrontEnd, Backend, FullStack |
| Desiderio Jordá     | Desiderio_Jordá@gmail.com     | DS · Febrero 2024 · Madrid    |          3 | HLF, BBDD, ML                        |
| Guillermo Borrego   | Guillermo_Borrego@gmail.com   | DS · Febrero 2024 · Madrid    |          3 | EDA, BBDD, Deployment                |
| Merche Prada        | Merche_Prada@gmail.com        | DS · Septiembre 2023 · Madrid |          3 | EDA, BBDD, Deployment                |
| Alejandra Vilaplana | Alejandra_Vilaplana@gmail.com | FS · Febrero 2024 · Valencia  |          3 | WebDev, FrontEnd, Backend            |
| Rita Olivares       | Rita_Olivares@gmail.com       | FS · Febrero 2024 · Valencia  |          3 | WebDev, FrontEnd, Backend            |
| Heraclio Duque      | Heraclio_Duque@gmail.com      | FS · Septiembre 2023 · Madrid |          3 | Backend, React, FullStack            |
| Teodoro Alberola    | Teodoro_Alberola@gmail.com    | FS · Septiembre 2023 · Madrid |          3 | WebDev, FrontEnd, React              |
| Chita Mancebo       | Chita_Mancebo@gmail.com       | DS · Febrero 2024 · Madrid    |          2 | HLF, BBDD                            |
| Isabel Ibáñez       | Isabel_Ibáñez@gmail.com       | DS · Febrero 2024 · Madrid    |          2 | HLF, BBDD                            |
| Joaquina Asensio    | Joaquina_Asensio@gmail.com    | DS · Febrero 2024 · Madrid    |          2 | HLF, EDA                             |
| Sergio Aguirre      | Sergio_Aguirre@gmail.com      | DS · Febrero 2024 · Madrid    |          2 | EDA, Deployment                      |
| Abraham Vélez       | Abraham_Vélez@gmail.com       | DS · Septiembre 2023 · Madrid |          2 | EDA, BBDD                            |
| Daniela Guitart     | Daniela_Guitart@gmail.com     | FS · Febrero 2024 · Valencia  |          2 | FrontEnd, Backend                    |
| Estefanía Valcárcel | Estefanía_Valcárcel@gmail.com | FS · Febrero 2024 · Valencia  |          2 | Backend, React                       |
| Noemí Vilanova      | Noemí_Vilanova@gmail.com      | FS · Febrero 2024 · Valencia  |          2 | FrontEnd, Backend                    |
| Timoteo Trillo      | Timoteo_Trillo@gmail.com      | FS · Febrero 2024 · Valencia  |          2 | WebDev, FullStack                    |
| Aitana Sebastián    | Aitana_Sebastián@gmail.com    | FS · Septiembre 2023 · Madrid |          2 | FrontEnd, React                      |
| Cleto Plana         | Cleto_Plana@gmail.com         | FS · Septiembre 2023 · Madrid |          2 | FrontEnd, React                      |
| Ester Sánchez       | Ester_Sánchez@gmail.com       | FS · Septiembre 2023 · Madrid |          2 | WebDev, React                        |

## Q7. Distribución de alumnos por número de proyectos aptos (0 a 5) en cada especialidad. Responde a «¿cuántos alumnos aprueban 5, 4, 3...?».

```sql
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
```

| especialidad   |   proyectos_aptos |   alumnos |   pct_alumnos |
|:---------------|------------------:|----------:|--------------:|
| DS             |                 5 |         6 |          24   |
| DS             |                 4 |        11 |          44   |
| DS             |                 3 |         5 |          20   |
| DS             |                 2 |         3 |          12   |
| FS             |                 5 |         5 |          18.5 |
| FS             |                 4 |         8 |          29.6 |
| FS             |                 3 |         7 |          25.9 |
| FS             |                 2 |         4 |          14.8 |
| FS             |                 1 |         3 |          11.1 |

## Q8. ¿En qué proyecto se produce el PRIMER «No Apto» de cada alumno?

Detecta en qué punto del temario empiezan las dificultades.

```sql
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
```

| especialidad   |   orden | proyecto   |   alumnos_que_tropiezan_aqui |
|:---------------|--------:|:-----------|-----------------------------:|
| DS             |       1 | HLF        |                            6 |
| DS             |       2 | EDA        |                           10 |
| DS             |       3 | BBDD       |                            1 |
| DS             |       4 | ML         |                            2 |
| FS             |       1 | WebDev     |                           11 |
| FS             |       2 | FrontEnd   |                            4 |
| FS             |       3 | Backend    |                            5 |
| FS             |       5 | FullStack  |                            2 |

## Q9. Equipo docente por clase: cuántos TA y LI tiene y ratio alumnos por docente.

LEFT JOIN para que salgan también las clases sin alumnos en los CSV.

```sql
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
```

| clase                           |   alumnos |   ta |   li |   alumnos_por_docente |
|:--------------------------------|----------:|-----:|-----:|----------------------:|
| DS · Septiembre 2023 · Madrid   |        15 |    3 |    1 |                   3.8 |
| DS · Febrero 2024 · Madrid      |        10 |    0 |    0 |                 nan   |
| FS · Septiembre 2023 · Madrid   |        14 |    1 |    1 |                   7   |
| FS · Septiembre 2023 · Valencia |         0 |    1 |    0 |                   0   |
| FS · Febrero 2024 · Madrid      |         0 |    1 |    0 |                   0   |
| FS · Febrero 2024 · Valencia    |        13 |    1 |    1 |                   6.5 |

## Q10. Clases con datos incompletos: sin alumnos cargados o sin Lead Instructor.

Control de calidad para la secretaría antes de cerrar la promoción.

```sql
SELECT vc.clase,
       (SELECT COUNT(*) FROM alumno a WHERE a.id_clase = vc.id_clase) AS alumnos,
       EXISTS (SELECT 1 FROM clase_docente cd
               WHERE cd.id_clase = vc.id_clase AND cd.rol = 'LI')      AS tiene_li
FROM v_clase vc
WHERE NOT EXISTS (SELECT 1 FROM alumno a WHERE a.id_clase = vc.id_clase)
   OR NOT EXISTS (SELECT 1 FROM clase_docente cd WHERE cd.id_clase = vc.id_clase AND cd.rol = 'LI')
ORDER BY vc.id_clase;
```

| clase                           |   alumnos | tiene_li   |
|:--------------------------------|----------:|:-----------|
| DS · Febrero 2024 · Madrid      |        10 | False      |
| FS · Septiembre 2023 · Valencia |         0 | False      |
| FS · Febrero 2024 · Madrid      |         0 | False      |

## Q11. Matriz clase × proyecto: % de aptos en cada posición del temario.

Una tabla dinámica (pivot) con FILTER: de un vistazo se ve qué clase falla en qué proyecto.

```sql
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
```

| clase                         |   p1 |   p2 |   p3 |   p4 |   p5 |
|:------------------------------|-----:|-----:|-----:|-----:|-----:|
| DS · Septiembre 2023 · Madrid |   87 |   53 |   87 |   87 |   93 |
| DS · Febrero 2024 · Madrid    |   60 |   60 |   50 |   90 |   80 |
| FS · Septiembre 2023 · Madrid |   57 |   71 |   79 |   64 |   71 |
| FS · Febrero 2024 · Valencia  |   62 |   54 |   46 |   77 |   77 |

## Q12. Comparativa por campus: alumnos, docentes y tasa de aptos.

```sql
SELECT ca.nombre AS campus,
       (SELECT COUNT(*) FROM alumno a JOIN clase c ON c.id_clase = a.id_clase
        WHERE c.id_campus = ca.id_campus)                              AS alumnos,
       (SELECT COUNT(DISTINCT cd.id_docente) FROM clase_docente cd JOIN clase c ON c.id_clase = cd.id_clase
        WHERE c.id_campus = ca.id_campus)                              AS docentes,
       (SELECT ROUND(100.0 * AVG(es_apto), 1) FROM v_resultado r
        WHERE r.campus = ca.nombre)                                    AS pct_apto
FROM campus ca
ORDER BY alumnos DESC;
```

| campus   |   alumnos |   docentes |   pct_apto |
|:---------|----------:|-----------:|-----------:|
| Madrid   |        39 |          7 |       73.3 |
| Valencia |        13 |          3 |       63.1 |

## Q13. Cada alumno debe tener exactamente un resultado por cada proyecto de su especialidad, y ninguno de otra. Si todo está bien, devuelve 0 filas.

```sql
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
```

_0 filas: no hay incoherencias._

## Q14. Las restricciones protegen los datos: estas órdenes FALLAN a propósito.

Cada orden se ejecuta en una transacción que se deshace. El error lo lanza la restricción indicada:

```sql
INSERT INTO alumno_proyecto VALUES (1, 1, 'Apta');
```
> `new row for relation "alumno_proyecto" violates check constraint "ck_alumno_proyecto_resultado"`

```sql
INSERT INTO alumno (nombre, email, id_clase) VALUES ('Duplicado', 'Jafet_Casals@gmail.com', 1);
```
> `duplicate key value violates unique constraint "uq_alumno_email"`

```sql
INSERT INTO clase_docente VALUES (1, 1, 'XX', 'Presencial');
```
> `new row for relation "clase_docente" violates check constraint "ck_clase_docente_rol"`
