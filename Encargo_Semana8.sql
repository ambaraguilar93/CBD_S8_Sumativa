-- USUARIO ADMIN/SYSDBA

-- Caso 1: Estrategia de seguridad

-- Creacion de usuarios

CREATE USER PRY2205_USER1 
    IDENTIFIED BY ClaveUsuario1
    DEFAULT TABLESPACE DATA             
    TEMPORARY TABLESPACE TEMP           
    QUOTA UNLIMITED ON DATA; 
    
CREATE USER PRY2205_USER2 
    IDENTIFIED BY ClaveUsuario2
    DEFAULT TABLESPACE DATA              
    TEMPORARY TABLESPACE TEMP
    QUOTA UNLIMITED ON DATA;                

-- Otorgar privilegios para conexion
GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

-- Creacion de roles
CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

-- Otorgar permisos a los roles que corresponda
GRANT CREATE TABLE TO PRY2205_ROL_D;
GRANT CREATE VIEW TO PRY2205_ROL_D;
GRANT CREATE PUBLIC SYNONYM TO PRY2205_ROL_D;
GRANT CREATE SYNONYM TO PRY2205_ROL_D;
GRANT CREATE ANY INDEX TO PRY2205_ROL_D;

-- Asignación de privilegios al rol PRY2205_ROL_P
GRANT CREATE SESSION TO PRY2205_ROL_P;
GRANT SELECT ANY TABLE TO PRY2205_ROL_P;

GRANT CREATE SEQUENCE TO PRY2205_ROL_P;
GRANT CREATE TABLE TO PRY2205_ROL_P;

-- Asignación de roles a los usuarios
GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- Creación de sinónimos públicos
CREATE PUBLIC SYNONYM syn_libro FOR PRY2205_USER1.libro;
CREATE PUBLIC SYNONYM syn_prestamo FOR PRY2205_USER1.prestamo;
CREATE PUBLIC SYNONYM syn_ejemplar FOR PRY2205_USER1.ejemplar;

-- USUARIO PRY2205_USER2

-- Caso 2: Creación de Informe 

DROP SEQUENCE SEQ_CONTROL_STOCK;
DROP TABLE control_stock_libros;

CREATE SEQUENCE SEQ_CONTROL_STOCK
START WITH 1
INCREMENT BY 1
NOCACHE;

CREATE TABLE control_stock_libros AS
SELECT 
    SEQ_CONTROL_STOCK.NEXTVAL AS "ID_CONTROL",
    x.*
FROM (
    SELECT 
        l.libroid AS "LIBRO_ID",
        l.nombre_libro AS "NOMBRE_LIBRO",
        COUNT(e.ejemplarid) AS "TOTAL_EJEMPLARES",
        COUNT(DISTINCT p.ejemplarid) AS "EN_PRESTAMO",
        COUNT(e.ejemplarid) - COUNT(DISTINCT p.ejemplarid) AS "DISPONIBLES",
        ROUND((COUNT(DISTINCT p.ejemplarid) / COUNT(e.ejemplarid)) * 100, 2) AS "PORCENTAJE_PRESTADO",
        CASE
            WHEN (COUNT(e.ejemplarid) - COUNT(DISTINCT p.ejemplarid)) > 2 THEN 'S'
            ELSE 'N'
        END AS "STOCK_CRITICO"
    FROM syn_libro l
    JOIN syn_ejemplar e ON l.libroid = e.libroid
    LEFT JOIN (
        SELECT libroid, ejemplarid
        FROM syn_prestamo
        WHERE fecha_inicio >= ADD_MONTHS(TRUNC(SYSDATE,'MM'), -24)
          AND empleadoid IN (150,180,190)
    ) p ON p.libroid = e.libroid AND p.ejemplarid = e.ejemplarid
    GROUP BY l.libroid, l.nombre_libro
    ORDER BY l.libroid
) x;
    
SELECT * FROM control_stock_libros
ORDER BY libro_id;

-- PRY2205_USER1

-- Caso 3: Optimización de sentencias SQL

DROP VIEW VW_DETALLE_MULTAS;

CREATE OR REPLACE VIEW VW_DETALLE_MULTAS AS

SELECT
    p.prestamoid AS "ID_PRESTAMO",
    a.nombre || ' ' || a.apaterno AS "NOMBRE_ALUMNO",
    c.descripcion AS "NOMBRE_CARRERA",
    l.libroid AS "ID_LIBRO",
    TO_CHAR(l.precio, 'L999G999G999', 'NLS_NUMERIC_CHARACTERS='',.''') AS "VALOR_LIBRO",
    TO_CHAR(p.fecha_termino, 'DD/MM/YYYY') AS "FECHA_TERMINO",
    TO_CHAR(p.fecha_entrega, 'DD/MM/YYYY') AS "FECHA_ENTREGA",
    GREATEST(NVL(p.fecha_entrega - p.fecha_termino, 0), 0) AS "DIAS_ATRASO",

    TO_CHAR(
    ROUND(l.precio * 0.03 * GREATEST(NVL(p.fecha_entrega - p.fecha_termino, 0), 0), 2),
    '$999G999G999' , 'NLS_NUMERIC_CHARACTERS='',.''') AS "VALOR_MULTA",
    
    LPAD(
    CASE 
        WHEN DECODE(c.carreraid,
                160, 0.04,
                180, 0.06,
                220, 0.02,
                320, 0.07,
                0) = 0
        THEN '0'
        ELSE TO_CHAR(
            DECODE(c.carreraid,
                160, 0.04,
                180, 0.06,
                220, 0.02,
                320, 0.07,
                0), '0D00', 'NLS_NUMERIC_CHARACTERS = '',.''')
    END, 25) AS "PORCENTAJE_REBAJA_MULTA",

    TO_CHAR(
    ROUND(l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino) 
    * (1 - DECODE(c.carreraid,
                180, 0.06,
                320, 0.07,
                160, 0.04,
                220, 0.02,
      0)), 2), '$999G999G999', 'NLS_NUMERIC_CHARACTERS='',.''')  AS "VALOR_REBAJADO"

FROM prestamo p

JOIN alumno a   ON p.alumnoid = a.alumnoid
JOIN carrera c  ON a.carreraid = c.carreraid
JOIN libro l    ON p.libroid = l.libroid

WHERE 
      p.fecha_termino BETWEEN
          TRUNC(ADD_MONTHS(SYSDATE, -24), 'YEAR') 
      AND (ADD_MONTHS(TRUNC(ADD_MONTHS(SYSDATE, -24), 'YEAR'), 12) - 1)
      AND p.fecha_entrega > p.fecha_termino

ORDER BY p.fecha_entrega DESC;

SELECT * FROM VW_DETALLE_MULTAS;

-- Indices para mejorar el plan de ejecución de la vista VW_DETALLE_MULTAS
CREATE INDEX IDX_PRESTAMO_FECHAS ON PRESTAMO (fecha_termino, fecha_entrega);
CREATE INDEX IDX_PRESTAMO_ALUMNO ON PRESTAMO (alumnoid);
CREATE INDEX IDX_PRESTAMO_LIBRO ON PRESTAMO (libroid);
CREATE INDEX IDX_ALUMNO_CARRERA ON ALUMNO (carreraid);

-- Consulta de prueba 

EXPLAIN PLAN FOR
SELECT *
FROM PRESTAMO
WHERE alumnoid = 100;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

EXPLAIN PLAN FOR
SELECT *
FROM PRESTAMO
WHERE fecha_termino BETWEEN DATE '2024-01-01' AND DATE '2024-12-31'
  AND fecha_entrega IS NULL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

EXPLAIN PLAN FOR
SELECT COUNT(*)
FROM PRESTAMO
WHERE libroid = 54210;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

EXPLAIN PLAN FOR
SELECT a.nombre, p.libroid, p.fecha_termino
FROM ALUMNO a
JOIN PRESTAMO p ON a.alumnoid = p.alumnoid
WHERE a.carreraid = 100;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);













