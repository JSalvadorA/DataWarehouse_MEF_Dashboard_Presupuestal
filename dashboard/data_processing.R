# ============================================================================
# DATA_PROCESSING.R - FUNCIONES ETL PARA DASHBOARD PRESUPUESTAL
# ============================================================================
# Funciones para cargar y procesar datos del DataWarehouse para Shiny
# Compatible con los archivos CSV exportados desde Python

# Cargar librerías necesarias
library(readr)
library(dplyr)
library(stringr)
library(lubridate)
library(DBI)
library(RSQLite)
library(scales)
library(tibble)

# ============================================================================
# CONFIGURACIÓN GLOBAL
# ============================================================================

# Configurar opciones globales
options(stringsAsFactors = FALSE)
options(scipen = 999)  # Evitar notación científica

# Directorios de datos
DATA_DIR <- "data_shiny"
LOGS_DIR <- "logs"

# Mapeo para corregir incompatibilidades geográficas
MAPEO_DEPARTAMENTOS <- c(
  "PROV.CONSTITUCIONAL DEL CALLAO" = "CALLAO"
)

# Paleta de colores del dashboard
COLORES <- list(
  primario = "#0D6ABF",
  secundario = "#00B9FF", 
  terciario = "#17A2B8",
  exito = "#28A745",
  warning = "#FFC107",
  danger = "#DC3545",
  info = "#6C757D",
  light = "#F8F9FA"
)

# ============================================================================
# FUNCIONES DE CARGA DE DATOS
# ============================================================================

#' Cargar metadatos de la exportación
cargar_metadata <- function() {
  metadata_path <- file.path(DATA_DIR, "metadata.R")
  
  if (file.exists(metadata_path)) {
    source(metadata_path)
    return(metadata)
  } else {
    warning("⚠️ Archivo metadata.R no encontrado")
    return(NULL)
  }
}

#' Cargar dimensión desde CSV
#' @param nombre_archivo Nombre del archivo CSV sin extensión
#' @param aplicar_limpieza Aplicar funciones de limpieza automática
cargar_dimension <- function(nombre_archivo, aplicar_limpieza = TRUE) {
  archivo_path <- file.path(DATA_DIR, paste0(nombre_archivo, ".csv"))
  
  if (!file.exists(archivo_path)) {
    stop(paste("❌ Archivo no encontrado:", archivo_path))
  }
  
  tryCatch({
    cat("📤 Cargando", nombre_archivo, "...\n")
    
    # Cargar CSV con configuración específica
    df <- read_csv(archivo_path, 
                   locale = locale(encoding = "UTF-8"),
                   col_types = cols(.default = col_character()),
                   na = c("", "NA", "NULL"))
    
    # Aplicar limpieza si se solicita
    if (aplicar_limpieza) {
      df <- limpiar_dimension(df, nombre_archivo)
    }
    
    cat("   ✅", nrow(df), "registros cargados\n")
    return(df)
    
  }, error = function(e) {
    stop(paste("❌ Error cargando", nombre_archivo, ":", e$message))
  })
}

#' Cargar todas las dimensiones
cargar_todas_dimensiones <- function() {
  cat("🔄 CARGANDO TODAS LAS DIMENSIONES...\n")
  
  dimensiones <- list()
  
  # Lista de dimensiones a cargar
  dim_archivos <- c(
    "dim_tiempo",
    "dim_gobierno", 
    "dim_programa",
    "dim_funcional",
    "dim_geografia",
    "dim_clasificador",
    "catalogo_geografico"
  )
  
  for (dim in dim_archivos) {
    dimensiones[[gsub("dim_", "", dim)]] <- cargar_dimension(dim)
  }
  
  cat("✅ Todas las dimensiones cargadas exitosamente\n")
  return(dimensiones)
}

#' Conectar a SQLite directamente (alternativa a CSV)
conectar_sqlite <- function(db_path = "presupuesto_dw_vectorizado.db") {
  if (!file.exists(db_path)) {
    stop(paste("❌ Base de datos no encontrada:", db_path))
  }
  
  tryCatch({
    conn <- dbConnect(SQLite(), db_path)
    cat("✅ Conectado a SQLite:", db_path, "\n")
    return(conn)
  }, error = function(e) {
    stop(paste("❌ Error conectando a SQLite:", e$message))
  })
}

# ============================================================================
# FUNCIONES DE LIMPIEZA Y TRANSFORMACIÓN
# ============================================================================

#' Limpiar datos de dimensión
#' @param df DataFrame a limpiar
#' @param tipo_dimension Tipo de dimensión para aplicar limpieza específica
limpiar_dimension <- function(df, tipo_dimension) {
  
  # Limpieza general
  df <- df %>%
    # Remover espacios extra
    mutate_if(is.character, str_trim) %>%
    # Convertir "NA" string a NA real
    mutate_all(~ifelse(. == "NA", NA, .))
  
  # Limpiezas específicas por tipo
  if (tipo_dimension == "dim_geografia") {
    df <- df %>%
      # Aplicar mapeo de departamentos
      mutate(nombre_dep = case_when(
        nombre_dep %in% names(MAPEO_DEPARTAMENTOS) ~ MAPEO_DEPARTAMENTOS[nombre_dep],
        TRUE ~ nombre_dep
      )) %>%
      # Asegurar códigos como character con padding
      mutate(
        cod_dep = str_pad(cod_dep, 2, pad = "0"),
        cod_prov = str_pad(cod_prov, 2, pad = "0"),
        cod_dist = str_pad(cod_dist, 2, pad = "0")
      )
  }
  
  if (tipo_dimension == "dim_tiempo") {
    df <- df %>%
      mutate(
        ano_eje = as.integer(ano_eje),
        mes = as.integer(mes),
        trimestre = as.integer(trimestre),
        semestre = as.integer(semestre)
      )
  }
  
  if (tipo_dimension == "dim_programa") {
    df <- df %>%
      # Limpiar descripciones muy largas
      mutate(
        desc_programa = str_sub(desc_programa, 1, 100),
        cod_programa = str_pad(cod_programa, 4, pad = "0")
      )
  }
  
  return(df)
}

#' Procesar datos para filtros de Shiny
crear_opciones_filtros <- function(dimensiones) {
  cat("🔧 Creando opciones para filtros...\n")
  
  opciones <- list()
  
  # Departamentos para filtro
  if ("geografia" %in% names(dimensiones)) {
    tryCatch({
      opciones$departamentos <- dimensiones$geografia %>%
        select(cod_dep, nombre_dep) %>%
        filter(!is.na(cod_dep), !is.na(nombre_dep), cod_dep != "", nombre_dep != "") %>%
        distinct() %>%
        arrange(nombre_dep) %>%
        deframe()
    }, error = function(e) {
      warning("Error procesando departamentos para filtros")
      opciones$departamentos <- c()
    })
  }
  
  # Años para filtro
  if ("tiempo" %in% names(dimensiones)) {
    tryCatch({
      opciones$anos <- dimensiones$tiempo %>%
        filter(!is.na(ano_eje)) %>%
        pull(ano_eje) %>%
        unique() %>%
        sort()
    }, error = function(e) {
      warning("Error procesando años para filtros")
      opciones$anos <- c()
    })
  }
  
  # Top programas para filtro
  if ("programa" %in% names(dimensiones)) {
    tryCatch({
      opciones$top_programas <- dimensiones$programa %>%
        filter(!is.na(cod_programa), !is.na(desc_programa), cod_programa != "", desc_programa != "") %>%
        slice_head(n = 50) %>%
        select(cod_programa, desc_programa) %>%
        mutate(
          programa_label = paste0(cod_programa, " - ", str_sub(desc_programa, 1, 50))
        ) %>%
        select(cod_programa, programa_label) %>%
        deframe()
    }, error = function(e) {
      warning("Error procesando programas para filtros")
      opciones$top_programas <- c()
    })
  }
  
  # Sectores de gobierno
  if ("gobierno" %in% names(dimensiones)) {
    tryCatch({
      opciones$sectores <- dimensiones$gobierno %>%
        select(cod_sector, desc_sector) %>%
        filter(!is.na(cod_sector), !is.na(desc_sector), cod_sector != "", desc_sector != "") %>%
        distinct() %>%
        arrange(desc_sector) %>%
        deframe()
    }, error = function(e) {
      warning("Error procesando sectores para filtros")
      opciones$sectores <- c()
    })
  }
  
  cat("   ✅ Opciones de filtros creadas\n")
  return(opciones)
}

# ============================================================================
# FUNCIONES DE AGREGACIÓN Y CÁLCULO
# ============================================================================

#' Calcular KPIs principales del dashboard
calcular_kpis_principales <- function(datos) {
  cat("📊 Calculando KPIs principales...\n")
  
  kpis <- datos %>%
    summarise(
      total_registros = n(),
      total_pia = sum(pia, na.rm = TRUE),
      total_pim = sum(pim, na.rm = TRUE),
      total_devengado = sum(devengado, na.rm = TRUE),
      total_girado = sum(girado, na.rm = TRUE),
      pct_ejecucion_presupuestal = ifelse(total_pim > 0, (total_devengado / total_pim) * 100, 0),
      pct_ejecucion_financiera = ifelse(total_devengado > 0, (total_girado / total_devengado) * 100, 0),
      promedio_devengado = mean(devengado, na.rm = TRUE),
      num_departamentos = n_distinct(nombre_dep, na.rm = TRUE),
      num_programas = n_distinct(cod_programa, na.rm = TRUE)
    ) %>%
    # Formatear números
    mutate(
      total_pia_fmt = dollar(total_pia, prefix = "S/ ", big.mark = ","),
      total_pim_fmt = dollar(total_pim, prefix = "S/ ", big.mark = ","),
      total_devengado_fmt = dollar(total_devengado, prefix = "S/ ", big.mark = ","),
      total_girado_fmt = dollar(total_girado, prefix = "S/ ", big.mark = ","),
      pct_ejecucion_presupuestal_fmt = paste0(round(pct_ejecucion_presupuestal, 1), "%"),
      pct_ejecucion_financiera_fmt = paste0(round(pct_ejecucion_financiera, 1), "%")
    )
  
  cat("   ✅ KPIs calculados\n")
  return(kpis)
}

#' Agregación por departamento
agregar_por_departamento <- function(datos, top_n = 10) {
  datos %>%
    group_by(nombre_dep) %>%
    summarise(
      registros = n(),
      total_pim = sum(pim, na.rm = TRUE),
      total_devengado = sum(devengado, na.rm = TRUE),
      total_girado = sum(girado, na.rm = TRUE),
      pct_ejecucion = ifelse(total_devengado > 0, (total_girado / total_devengado) * 100, 0),
      .groups = "drop"
    ) %>%
    arrange(desc(total_devengado)) %>%
    slice_head(n = top_n) %>%
    mutate(
      total_devengado_millones = total_devengado / 1e6,
      pct_ejecucion_fmt = paste0(round(pct_ejecucion, 1), "%")
    )
}

#' Agregación por programa presupuestal
agregar_por_programa <- function(datos, top_n = 15) {
  datos %>%
    group_by(cod_programa, desc_programa) %>%
    summarise(
      registros = n(),
      departamentos = n_distinct(nombre_dep, na.rm = TRUE),
      total_pim = sum(pim, na.rm = TRUE),
      total_devengado = sum(devengado, na.rm = TRUE),
      pct_ejecucion = ifelse(total_pim > 0, (total_devengado / total_pim) * 100, 0),
      .groups = "drop"
    ) %>%
    arrange(desc(total_devengado)) %>%
    slice_head(n = top_n) %>%
    mutate(
      desc_programa_corta = str_sub(desc_programa, 1, 40),
      total_devengado_millones = total_devengado / 1e6
    )
}

#' Evolución temporal mensual
calcular_evolucion_temporal <- function(datos) {
  datos %>%
    group_by(ano_eje, mes, descripcion_mes) %>%
    summarise(
      registros = n(),
      total_devengado = sum(devengado, na.rm = TRUE),
      total_girado = sum(girado, na.rm = TRUE),
      .groups = "drop"
    ) %>%
    arrange(ano_eje, mes) %>%
    mutate(
      fecha_label = paste(descripcion_mes, ano_eje),
      devengado_acumulado = cumsum(total_devengado),
      girado_acumulado = cumsum(total_girado)
    )
}

# ============================================================================
# FUNCIONES DE UTILIDAD
# ============================================================================

#' Formatear números para mostrar en dashboard
formatear_numero <- function(x, tipo = "currency") {
  if (tipo == "currency") {
    return(dollar(x, prefix = "S/ ", big.mark = ",", accuracy = 0.01))
  } else if (tipo == "percent") {
    return(paste0(round(x, 1), "%"))
  } else if (tipo == "integer") {
    return(comma(x, accuracy = 1))
  } else {
    return(comma(x))
  }
}

#' Validar integridad de datos cargados
validar_datos <- function(datos, dimensiones) {
  cat("🔍 Validando integridad de datos...\n")
  
  validaciones <- list()
  
  # Validar registros no vacíos
  validaciones$registros_totales <- nrow(datos)
  validaciones$registros_validos <- sum(complete.cases(datos))
  
  # Validar rangos de valores
  if ("devengado" %in% names(datos)) {
    validaciones$devengado_negativo <- sum(datos$devengado < 0, na.rm = TRUE)
    validaciones$devengado_cero <- sum(datos$devengado == 0, na.rm = TRUE)
  }
  
  # Validar códigos únicos en dimensiones
  if ("tiempo" %in% names(dimensiones)) {
    validaciones$años_disponibles <- length(unique(dimensiones$tiempo$ano_eje))
  }
  
  cat("   ✅ Validación completada\n")
  return(validaciones)
}

#' Logging de operaciones
log_operacion <- function(mensaje, tipo = "INFO") {
  timestamp <- format(Sys.time(), "%Y-%m-%d %H:%M:%S")
  log_msg <- paste0("[", timestamp, "] [", tipo, "] ", mensaje)
  
  cat(log_msg, "\n")
  
  # Opcional: escribir a archivo de log
  if (!dir.exists(LOGS_DIR)) {
    dir.create(LOGS_DIR, recursive = TRUE)
  }
  
  log_file <- file.path(LOGS_DIR, paste0("dashboard_", Sys.Date(), ".log"))
  write(log_msg, file = log_file, append = TRUE)
}

# ============================================================================
# FUNCIÓN PRINCIPAL DE INICIALIZACIÓN
# ============================================================================

#' Inicializar datos para el dashboard
inicializar_datos_dashboard <- function(usar_sqlite = FALSE) {
  log_operacion("Iniciando carga de datos para dashboard", "INFO")
  
  tryCatch({
    if (usar_sqlite) {
      log_operacion("Modo SQLite activado", "INFO")
      conn <- conectar_sqlite()
      # Aquí iría la lógica para cargar desde SQLite
      # Por ahora usaremos CSV
      dbDisconnect(conn)
    }
    
    # Cargar dimensiones desde CSV
    dimensiones <- cargar_todas_dimensiones()
    
    # Crear opciones para filtros
    opciones_filtros <- crear_opciones_filtros(dimensiones)
    
    # Cargar metadatos
    metadata <- cargar_metadata()
    
    log_operacion("Datos cargados exitosamente", "SUCCESS")
    
    return(list(
      dimensiones = dimensiones,
      opciones_filtros = opciones_filtros,
      metadata = metadata,
      colores = COLORES
    ))
    
  }, error = function(e) {
    log_operacion(paste("Error inicializando datos:", e$message), "ERROR")
    stop(e)
  })
}

# ============================================================================
# MENSAJE DE INICIALIZACIÓN
# ============================================================================

cat("✅ data_processing.R cargado exitosamente\n")
cat("📚 Funciones disponibles:\n")
cat("   • inicializar_datos_dashboard()\n")
cat("   • cargar_dimension(nombre_archivo)\n")
cat("   • calcular_kpis_principales(datos)\n")
cat("   • agregar_por_departamento(datos)\n")
cat("   • formatear_numero(x, tipo)\n")
cat("🎯 Usar inicializar_datos_dashboard() para comenzar\n")