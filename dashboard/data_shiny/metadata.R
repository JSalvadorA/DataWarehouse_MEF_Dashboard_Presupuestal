# METADATA DE EXPORTACIÓN DATAWAREHOUSE
# Generado: 2025-08-25 17:39:44

metadata <- list(
  fecha_exportacion = '2025-08-25 17:39:44',
  fuente_db = 'presupuesto_dw_vectorizado.db',
  total_registros = 3379099,
  archivos = c(
    'dim_tiempo.csv',
    'dim_gobierno.csv',
    'dim_programa.csv',
    'dim_funcional.csv',
    'dim_geografia.csv',
    'dim_clasificador.csv',
    'fact_ejecucion_completo.csv',
    'resumen_ejecutivo.csv',
    'catalogo_geografico.csv',
  ),
  tablas = list(
    DimTiempo = 12,
    DimGobierno = 2451,
    DimPrograma = 60620,
    DimFuncional = 20626,
    DimGeografia = 2089,
    DimClasificadorGasto = 2928,
    FactEjecucion = 3036849,
    ResumenEjecutivo = 253524,
  )
)
