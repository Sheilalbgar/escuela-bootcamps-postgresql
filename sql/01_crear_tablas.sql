-- =====================================================================
-- 01_crear_tablas.sql
-- Modelo relacional (3FN) de la escuela de bootcamps · PostgreSQL
-- ---------------------------------------------------------------------
-- Convenciones de nombres:
--   · Tablas y columnas en snake_case, en singular.
--   · Claves primarias: id_<tabla>.
--   · Tablas puente (relaciones N:M): <tabla1>_<tabla2>, con los nombres
--     de las dos entidades que unen en orden alfabético
--     (alumno_proyecto, clase_docente).
--   · Restricciones con nombre: pk_, fk_, uq_, ck_ (así los errores
--     dicen exactamente qué regla se ha incumplido).
-- El script se puede ejecutar varias veces: borra y vuelve a crear todo.
-- =====================================================================

DROP TABLE IF EXISTS alumno_proyecto, clase_docente, alumno, proyecto,
                     docente, clase, especialidad, promo, campus CASCADE;

-- ---------------------------------------------------------------------
-- Catálogos
-- ---------------------------------------------------------------------
CREATE TABLE especialidad (
    id_especialidad INT GENERATED ALWAYS AS IDENTITY,
    codigo          VARCHAR(10)  NOT NULL,          -- DS, FS
    nombre          VARCHAR(100) NOT NULL,          -- Data Science, Full Stack
    CONSTRAINT pk_especialidad        PRIMARY KEY (id_especialidad),
    CONSTRAINT uq_especialidad_codigo UNIQUE (codigo),
    CONSTRAINT uq_especialidad_nombre UNIQUE (nombre)
);

CREATE TABLE promo (
    id_promo       INT GENERATED ALWAYS AS IDENTITY,
    nombre         VARCHAR(50) NOT NULL,            -- Septiembre, Febrero
    fecha_comienzo DATE        NOT NULL,
    CONSTRAINT pk_promo PRIMARY KEY (id_promo),
    -- «Septiembre» se repetirá cada año: lo que no se repite es nombre + fecha
    CONSTRAINT uq_promo UNIQUE (nombre, fecha_comienzo)
);

CREATE TABLE campus (
    id_campus INT GENERATED ALWAYS AS IDENTITY,
    nombre    VARCHAR(100) NOT NULL,
    CONSTRAINT pk_campus        PRIMARY KEY (id_campus),
    CONSTRAINT uq_campus_nombre UNIQUE (nombre)
);

-- ---------------------------------------------------------------------
-- Entidades
-- ---------------------------------------------------------------------
-- Una clase es una especialidad, en una promoción, en un campus.
CREATE TABLE clase (
    id_clase        INT GENERATED ALWAYS AS IDENTITY,
    id_especialidad INT NOT NULL,
    id_promo        INT NOT NULL,
    id_campus       INT NOT NULL,
    CONSTRAINT pk_clase PRIMARY KEY (id_clase),
    CONSTRAINT fk_clase_especialidad FOREIGN KEY (id_especialidad) REFERENCES especialidad (id_especialidad),
    CONSTRAINT fk_clase_promo        FOREIGN KEY (id_promo)        REFERENCES promo (id_promo),
    CONSTRAINT fk_clase_campus       FOREIGN KEY (id_campus)       REFERENCES campus (id_campus),
    -- no puede haber dos clases de DS, promo Septiembre 2023, en Madrid
    CONSTRAINT uq_clase UNIQUE (id_especialidad, id_promo, id_campus)
);

CREATE TABLE proyecto (
    id_proyecto     INT GENERATED ALWAYS AS IDENTITY,
    nombre          VARCHAR(100) NOT NULL,
    orden           SMALLINT     NOT NULL,          -- posición en el temario (1 = primero)
    id_especialidad INT          NOT NULL,
    CONSTRAINT pk_proyecto PRIMARY KEY (id_proyecto),
    CONSTRAINT fk_proyecto_especialidad FOREIGN KEY (id_especialidad) REFERENCES especialidad (id_especialidad),
    CONSTRAINT uq_proyecto_nombre UNIQUE (id_especialidad, nombre),
    CONSTRAINT uq_proyecto_orden  UNIQUE (id_especialidad, orden),
    CONSTRAINT ck_proyecto_orden  CHECK (orden > 0)
);

-- La matrícula: cada alumno pertenece a UNA clase.
CREATE TABLE alumno (
    id_alumno INT GENERATED ALWAYS AS IDENTITY,
    nombre    VARCHAR(100) NOT NULL,
    email     VARCHAR(100) NOT NULL,
    id_clase  INT          NOT NULL,
    CONSTRAINT pk_alumno PRIMARY KEY (id_alumno),
    CONSTRAINT fk_alumno_clase FOREIGN KEY (id_clase) REFERENCES clase (id_clase),
    -- un mismo email no se puede matricular dos veces
    CONSTRAINT uq_alumno_email UNIQUE (email),
    CONSTRAINT ck_alumno_email CHECK (email LIKE '_%@_%._%')
);

CREATE TABLE docente (
    id_docente INT GENERATED ALWAYS AS IDENTITY,
    nombre     VARCHAR(100) NOT NULL,
    CONSTRAINT pk_docente PRIMARY KEY (id_docente)
);

-- ---------------------------------------------------------------------
-- Tablas puente (N:M)
-- ---------------------------------------------------------------------
-- Resultado de cada alumno en cada proyecto
CREATE TABLE alumno_proyecto (
    id_alumno   INT        NOT NULL,
    id_proyecto INT        NOT NULL,
    resultado   VARCHAR(7) NOT NULL,
    CONSTRAINT pk_alumno_proyecto PRIMARY KEY (id_alumno, id_proyecto),
    CONSTRAINT fk_alumno_proyecto_alumno   FOREIGN KEY (id_alumno)   REFERENCES alumno (id_alumno) ON DELETE CASCADE,
    CONSTRAINT fk_alumno_proyecto_proyecto FOREIGN KEY (id_proyecto) REFERENCES proyecto (id_proyecto),
    CONSTRAINT ck_alumno_proyecto_resultado CHECK (resultado IN ('Apto', 'No Apto'))
);

-- Docentes asignados a cada clase, con su rol y modalidad
CREATE TABLE clase_docente (
    id_clase   INT         NOT NULL,
    id_docente INT         NOT NULL,
    rol        VARCHAR(2)  NOT NULL,                -- TA = Teacher Assistant, LI = Lead Instructor
    modalidad  VARCHAR(20) NOT NULL,
    CONSTRAINT pk_clase_docente PRIMARY KEY (id_clase, id_docente),
    CONSTRAINT fk_clase_docente_clase   FOREIGN KEY (id_clase)   REFERENCES clase (id_clase) ON DELETE CASCADE,
    CONSTRAINT fk_clase_docente_docente FOREIGN KEY (id_docente) REFERENCES docente (id_docente) ON DELETE CASCADE,
    CONSTRAINT ck_clase_docente_rol       CHECK (rol IN ('TA', 'LI')),
    CONSTRAINT ck_clase_docente_modalidad CHECK (modalidad IN ('Presencial', 'Online'))
);

-- ---------------------------------------------------------------------
-- Índices: PostgreSQL indexa solo las PK y los UNIQUE, no las FK.
-- Estos aceleran los JOIN que más se usan.
-- ---------------------------------------------------------------------
CREATE INDEX ix_alumno_id_clase            ON alumno (id_clase);
CREATE INDEX ix_alumno_proyecto_proyecto   ON alumno_proyecto (id_proyecto);
CREATE INDEX ix_clase_docente_docente      ON clase_docente (id_docente);
CREATE INDEX ix_proyecto_id_especialidad   ON proyecto (id_especialidad);
