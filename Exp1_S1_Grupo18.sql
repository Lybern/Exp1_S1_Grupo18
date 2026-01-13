/* =============================================================================
   CONFIGURACION DE PARAMETROS (Uso de ACCEPT)
   Esta seccion permite que el script cumpla con el requisito de ser parametrico 
   y la captura de informacion mediante ventanas emergentes.
   ============================================================================= */

ACCEPT param_run         PROMPT 'Ingrese RUN del cliente (sin DV): '
ACCEPT param_peso_base   PROMPT 'Ingrese Peso Base (ej: 1200): '
ACCEPT param_extra_1     PROMPT 'Ingrese Extra Tramo 1: '
ACCEPT param_extra_2     PROMPT 'Ingrese Extra Tramo 2: '
ACCEPT param_extra_3     PROMPT 'Ingrese Extra Tramo 3: '
ACCEPT parm_max_1        PROMPT 'Ingrese Maximo Tramo 1: '
ACCEPT parm_max_2        PROMPT 'Ingrese Maximo Tramo 2: '

ACCEPT param_num_cliente PROMPT 'Caso 2 - Ingrese Nro de Cliente: '
ACCEPT param_nro_credito PROMPT 'Caso 2 - Ingrese Nro de Credito: '
ACCEPT param_cant_cuotas PROMPT 'Caso 2 - Cantidad de cuotas: '

/* ============================================
   CASO 1
   ============================================ */

-- Bloque DECLARE: Se definen las variables que viviran en la memoria durante la ejecucion
DECLARE
    -- v_run_cliente: Almacena el RUN capturado por el parametro interactivo &param_run
    v_run_cliente        CLIENTE.NUMRUN%TYPE := &param_run; 

    -- v_peso_base: Almacena el valor base para el calculo de puntos/pesos
    v_peso_base          NUMBER := &param_peso_base; 

    -- Variables para pesos extra segun el tramo del monto solicitado
    v_extra_tramo_1      NUMBER := &param_extra_1; 
    v_extra_tramo_2      NUMBER := &param_extra_2; 
    v_extra_tramo_3      NUMBER := &param_extra_3; 

    -- Variables de topes de tramos para la logica condicional
    v_tramo_1_max        NUMBER := &parm_max_1; 
    v_tramo_2_max        NUMBER := &parm_max_2; 

    /* ================================
       VARIABLES DE PROCESO
       ================================ */
    v_nro_cliente        CLIENTE.NRO_CLIENTE%TYPE;
    v_run_completo       CLIENTE_TODOSUMA.RUN_CLIENTE%TYPE;
    v_nombre_cliente     CLIENTE_TODOSUMA.NOMBRE_CLIENTE%TYPE;
    v_tipo_cliente       TIPO_CLIENTE.NOMBRE_TIPO_CLIENTE%TYPE;

    v_total_monto        NUMBER := 0;
    v_total_pesos        NUMBER := 0;
    v_pesos_base         NUMBER := 0;
    v_pesos_extra        NUMBER := 0;

    -- v_anio_proceso: Usa EXTRACT y SYSDATE para calcular el ano anterior de forma dinamica
    v_anio_proceso       NUMBER := EXTRACT(YEAR FROM SYSDATE) - 1;

BEGIN
    /* SELECT INTO: Recupera datos del cliente uniendo (JOIN) tablas y los guarda en variables */
    SELECT c.nro_cliente,
           c.numrun || '-' || c.dvrun,
           c.pnombre || ' ' || c.snombre || ' ' || c.appaterno || ' ' || c.apmaterno,
           tc.nombre_tipo_cliente
    INTO   v_nro_cliente,
           v_run_completo,
           v_nombre_cliente,
           v_tipo_cliente
    FROM   cliente c
           JOIN tipo_cliente tc ON c.cod_tipo_cliente = tc.cod_tipo_cliente
    WHERE  c.numrun = v_run_cliente;

    /* SUM y NVL: Suma los montos de la tabla credito_cliente; si no hay datos, asegura un 0 */
    SELECT NVL(SUM(monto_solicitado), 0)
    INTO   v_total_monto
    FROM   credito_cliente
    WHERE  nro_cliente = v_nro_cliente
    AND    EXTRACT(YEAR FROM fecha_otorga_cred) = v_anio_proceso;

    /* TRUNC: Se usa para calcular cuantas veces cabe 100.000 en el monto total solicitado */
    v_pesos_base := TRUNC(v_total_monto / 100000) * v_peso_base;

    /* IF / ELSE: Estructura de control para aplicar logica solo si el tipo de cliente coincide */
    IF v_tipo_cliente = 'Trabajadores independientes' THEN

        IF v_total_monto < v_tramo_1_max THEN
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_1;
        ELSIF v_total_monto <= v_tramo_2_max THEN
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_2;
        ELSE
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_3;
        END IF;

    END IF;

    -- Calculo final sumando base mas extra
    v_total_pesos := v_pesos_base + v_pesos_extra;

    /* INSERT: Registra el resultado del procesamiento en la tabla de destino */
    INSERT INTO cliente_todosuma
    (nro_cliente,
     run_cliente,
     nombre_cliente,
     tipo_cliente,
     monto_solic_creditos,
     monto_pesos_todosuma)
    VALUES
    (v_nro_cliente,
     v_run_completo,
     v_nombre_cliente,
     v_tipo_cliente,
     v_total_monto,
     v_total_pesos);

    -- COMMIT: Hace permanentes los cambios en la base de datos
    COMMIT;

EXCEPTION
    -- Manejo de errores para cuando la consulta principal no encuentra al RUN ingresado
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Cliente no existe o no tiene créditos en el período.');

    -- Manejo de errores generales (OTHERS) para evitar caida catastrofica del script
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        ROLLBACK; -- Deshace cambios en caso de error
END;
/

-- Tabla informe: Sentencia SQL de consulta para visualizar los resultados
SELECT
    nro_cliente           AS "NRO_CLIENTE",
    run_cliente           AS "RUN_CLIENTE",
    nombre_cliente        AS "NOMBRE_CLIENTE",
    tipo_cliente          AS "TIPO_CLIENTE",
    monto_solic_creditos  AS "MONTO_SOLIC_CREDITOS",
    monto_pesos_todosuma  AS "MONTO_PESOS_TODOSUMA"
FROM cliente_todosuma
ORDER BY MONTO_SOLIC_CREDITOS DESC;


/* ============================================
   CASO 2
   ============================================ */
        
DECLARE
    /* =====================================================
       PARÁMETROS DE ENTRADA
       ===================================================== */
    -- Se inicializan las variables con los valores ingresados en los prompts de ACCEPT
    v_nro_cliente        CREDITO_CLIENTE.NRO_CLIENTE%TYPE := &param_num_cliente; 
    v_nro_solic_credito  CREDITO_CLIENTE.NRO_SOLIC_CREDITO%TYPE := &param_nro_credito; 
    v_cant_cuotas_post   NUMBER := &param_cant_cuotas; 

    /* =====================================================
       VARIABLES DE PROCESO
       ===================================================== */
    v_cod_credito        CREDITO_CLIENTE.COD_CREDITO%TYPE;
    v_tipo_credito       VARCHAR2(20);

    v_nro_ultima_cuota   CUOTA_CREDITO_CLIENTE.NRO_CUOTA%TYPE;
    v_fecha_ultima_cuota CUOTA_CREDITO_CLIENTE.FECHA_VENC_CUOTA%TYPE;
    v_valor_ultima_cuota CUOTA_CREDITO_CLIENTE.VALOR_CUOTA%TYPE;

    v_interes            NUMBER := 0;
    v_nueva_fecha        DATE;
    v_nuevo_valor        NUMBER;

    v_total_creditos     NUMBER := 0;
    v_anio_proceso       NUMBER := EXTRACT(YEAR FROM SYSDATE) - 1;

BEGIN
    /* SELECT INTO: Busca el codigo de credito del cliente especifico */
    SELECT cod_credito
    INTO   v_cod_credito
    FROM   credito_cliente
    WHERE  nro_solic_credito = v_nro_solic_credito
    AND    nro_cliente       = v_nro_cliente;

    /* IF / ELSIF: Determina el tipo de credito de forma logica basandose en el codigo numerico */
    IF v_cod_credito = 1 THEN
        v_tipo_credito := 'HIPOTECARIO';
    ELSIF v_cod_credito = 2 THEN
        v_tipo_credito := 'CONSUMO';
    ELSIF v_cod_credito = 3 THEN
        v_tipo_credito := 'AUTOMOTRIZ';
    END IF;

    /* SELECT con Subconsulta: Obtiene los datos de la ultima cuota registrada para ese credito */
    SELECT nro_cuota,
           fecha_venc_cuota,
           valor_cuota
    INTO   v_nro_ultima_cuota,
           v_fecha_ultima_cuota,
           v_valor_ultima_cuota
    FROM   cuota_credito_cliente
    WHERE  nro_solic_credito = v_nro_solic_credito
    AND    nro_cuota = (
            SELECT MAX(nro_cuota)
            FROM   cuota_credito_cliente
            WHERE  nro_solic_credito = v_nro_solic_credito
           );

    /* Logica condicional para definir la tasa de interes segun el producto y cuotas postergadas */
    IF v_tipo_credito = 'HIPOTECARIO' THEN
        IF v_cant_cuotas_post = 1 THEN
            v_interes := 0;
        ELSE
            v_interes := 0.005;
        END IF;
    ELSIF v_tipo_credito = 'CONSUMO' THEN
        v_interes := 0.01;
    ELSIF v_tipo_credito = 'AUTOMOTRIZ' THEN
        v_interes := 0.02;
    END IF;

    /* FOR LOOP: Ciclo que se repite 'n' veces segun las cuotas que se desean postergar */
    FOR i IN 1 .. v_cant_cuotas_post LOOP

        -- ADD_MONTHS: Calcula la nueva fecha sumando meses a la fecha de la ultima cuota
        v_nueva_fecha := ADD_MONTHS(v_fecha_ultima_cuota, i);
        v_nuevo_valor := v_valor_ultima_cuota + (v_valor_ultima_cuota * v_interes);

        /* INSERT: Agrega las nuevas cuotas a la tabla cuota_credito_cliente */
        INSERT INTO cuota_credito_cliente
        (nro_solic_credito,
         nro_cuota,
         fecha_venc_cuota,
         valor_cuota,
         fecha_pago_cuota,
         monto_pagado,
         saldo_por_pagar,
         cod_forma_pago)
        VALUES
        (v_nro_solic_credito,
         v_nro_ultima_cuota + i,
         v_nueva_fecha,
         ROUND(v_nuevo_valor), -- Redondeo del valor calculado
         NULL,
         NULL,
         NULL,
         NULL);
    END LOOP;

    /* COUNT: Cuenta si el cliente tiene mas de un credito para aplicar beneficio de condonacion */
    SELECT COUNT(*)
    INTO   v_total_creditos
    FROM   credito_cliente
    WHERE  nro_cliente = v_nro_cliente
    AND    EXTRACT(YEAR FROM fecha_otorga_cred) = v_anio_proceso;

    /* UPDATE: Si califica, actualiza la ultima cuota original marcandola como pagada */
    IF v_total_creditos > 1 THEN
        UPDATE cuota_credito_cliente
        SET    fecha_pago_cuota = fecha_venc_cuota,
               monto_pagado     = valor_cuota
        WHERE  nro_solic_credito = v_nro_solic_credito
        AND    nro_cuota         = v_nro_ultima_cuota;
    END IF;

    COMMIT;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Cliente o crédito no encontrado.');
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(SQLERRM);
        ROLLBACK;
END;
/

-- Tabla informe: Consulta SQL para revisar las cuotas generadas
SELECT
    nro_solic_credito    AS "NRO_SOLIC_CREDITO",
    nro_cuota            AS "NRO_CUOTA",
    fecha_venc_cuota     AS "FECHA_VENC_CUOTA",
    valor_cuota          AS "VALOR_CUOTA",
    fecha_pago_cuota     AS "FECHA_PAGO_CUOTA",
    monto_pagado         AS "MONTO_PAGADO",
    saldo_por_pagar      AS "SALDO_POR_PAGAR",
    cod_forma_pago       AS "COD_FORMA_PAGO"
FROM cuota_credito_cliente
WHERE nro_solic_credito IN (&param_nro_credito)
ORDER BY nro_solic_credito, nro_cuota;