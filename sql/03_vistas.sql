-- =====================================================================
-- 03_vistas.sql
-- Vistas: consultas guardadas con nombre. Esconden los JOIN y dejan las
-- consultas de negocio (04) cortas y legibles.
-- =====================================================================

-- Una fila por clase con sus datos legibles
CREATE OR REPLACE VIEW v_clase AS
SELECT cl.id_clase,
       e.codigo  AS especialidad,
       e.nombre  AS especialidad_nombre,
       p.nombre  AS promo,
       p.fecha_comienzo,
       ca.nombre AS campus,
       e.codigo || ' · ' || p.nombre || ' ' || EXTRACT(YEAR FROM p.fecha_comienzo) || ' · ' || ca.nombre AS clase
FROM clase cl
JOIN especialidad e ON e.id_especialidad = cl.id_especialidad
JOIN promo        p ON p.id_promo        = cl.id_promo
JOIN campus      ca ON ca.id_campus      = cl.id_campus;

-- Una fila por alumno y proyecto, con todo el contexto
CREATE OR REPLACE VIEW v_resultado AS
SELECT a.id_alumno,
       a.nombre  AS alumno,
       a.email,
       vc.id_clase,
       vc.clase,
       vc.especialidad,
       vc.promo,
       vc.fecha_comienzo,
       vc.campus,
       pr.orden,
       pr.nombre AS proyecto,
       ap.resultado,
       (ap.resultado = 'Apto')::INT AS es_apto     -- 1/0: permite hacer AVG y SUM
FROM alumno_proyecto ap
JOIN alumno   a  ON a.id_alumno    = ap.id_alumno
JOIN proyecto pr ON pr.id_proyecto = ap.id_proyecto
JOIN v_clase  vc ON vc.id_clase    = a.id_clase;

-- Equipo docente de cada clase
CREATE OR REPLACE VIEW v_equipo_docente AS
SELECT vc.id_clase, vc.clase, vc.especialidad, vc.campus,
       d.id_docente, d.nombre AS docente, cd.rol, cd.modalidad
FROM clase_docente cd
JOIN docente d  ON d.id_docente = cd.id_docente
JOIN v_clase vc ON vc.id_clase  = cd.id_clase;
