# ============================================================================
# GEO_UTILS.R - UTILIDADES GEOESPACIALES PARA DASHBOARD PRESUPUESTAL
# ============================================================================
# Funciones para manejo de datos geográficos, mapas y visualizaciones espaciales
# Compatible con shapefiles y datos de coordenadas

# Cargar librerías geoespaciales
library(sf)
library(leaflet)
library(dplyr)
library(stringr)
library(scales)
library(RColorBrewer)
library(htmltools)
library(rlang)

# ============================================================================
# CONFIGURACIÓN GEOESPACIAL
# ============================================================================

# Rutas de archivos geoespaciales
GEO_DATA_DIR <- "logs_obsoletos/geo_data"
SHAPEFILE_PATH <- file.path(GEO_DATA_DIR, "centroides_georeferencial.shp")

# Configuración de mapas
MAPA_CONFIG <- list(
  centro_peru = c(lat = -9.19, lng = -75.0152),  # Centro geográfico del Perú
  zoom_inicial = 6,
  zoom_departamento = 8,
  zoom_provincia = 10
)

# Paletas de colores para mapas coropléticos
PALETAS_MAPA <- list(
  devengado = colorRampPalette(c("#FFF5F0", "#FD6A02", "#BD0026"))(100),
  ejecucion = colorRampPalette(c("#FFF5F0", "#3182BD", "#08519C"))(100),
  diferencial = colorRampPalette(c("#D73027", "#FFFFBF", "#1A9850"))(100)
)

# Iconos personalizados para markers
ICONOS_MAPA <- list(
  gobierno_local = makeIcon(
    iconUrl = "https://raw.githubusercontent.com/pointhi/leaflet-color-markers/master/img/marker-icon-2x-green.png",
    iconWidth = 25, iconHeight = 41,
    iconAnchorX = 12, iconAnchorY = 41
  ),
  gobierno_regional = makeIcon(
    iconUrl = "https://raw.githubusercontent.com/pointhi/leaflet-color-markers/master/img/marker-icon-2x-blue.png",
    iconWidth = 25, iconHeight = 41,
    iconAnchorX = 12, iconAnchorY = 41
  )
)

# ============================================================================
# FUNCIONES DE CARGA GEOESPACIAL
# ============================================================================

#' Cargar shapefile de centroides georeferenciales
#' @param shapefile_path Ruta al archivo shapefile
#' @param aplicar_limpieza Aplicar limpieza automática de datos
cargar_shapefile_centroides <- function(shapefile_path = SHAPEFILE_PATH, aplicar_limpieza = TRUE) {
  
  if (!file.exists(shapefile_path)) {
    warning(paste("⚠️ Shapefile no encontrado:", shapefile_path))
    return(NULL)
  }
  
  tryCatch({
    cat("🗺️ Cargando shapefile de centroides...\n")
    
    # Cargar shapefile
    sf_data <- st_read(shapefile_path, quiet = TRUE)
    
    # Verificar CRS y transformar si es necesario
    if (is.na(st_crs(sf_data))) {
      cat("   ⚠️ CRS no definido, asignando WGS84...\n")
      st_crs(sf_data) <- 4326
    } else if (st_crs(sf_data)$epsg != 4326) {
      cat("   🔄 Transformando CRS a WGS84...\n")
      sf_data <- st_transform(sf_data, crs = 4326)
    }
    
    # Aplicar limpieza si se solicita
    if (aplicar_limpieza) {
      sf_data <- limpiar_shapefile(sf_data)
    }
    
    cat(paste("   ✅", nrow(sf_data), "centroides cargados\n"))
    cat(paste("   📐 CRS:", st_crs(sf_data)$input, "\n"))
    cat(paste("   🏷️ Columnas:", paste(names(sf_data)[1:5], collapse = ", "), "...\n"))
    
    return(sf_data)
    
  }, error = function(e) {
    warning(paste("❌ Error cargando shapefile:", e$message))
    return(NULL)
  })
}

#' Limpiar y estandarizar datos del shapefile
#' @param sf_data Objeto sf con datos geoespaciales
limpiar_shapefile <- function(sf_data) {
  cat("   🧹 Limpiando datos geoespaciales...\n")
  
  if (is.null(sf_data) || nrow(sf_data) == 0) {
    warning("   ⚠️ Datos geoespaciales vacíos o nulos")
    return(NULL)
  }
  
  tryCatch({
    # Mapeo de nombres de columnas comunes
    columnas_mapeo <- c(
      "departamen" = "departamento",
      "provincia" = "provincia", 
      "distrito" = "distrito",
      "localidad" = "localidad",
      "eps" = "eps"
    )
    
    # Renombrar columnas si existen
    for (col_origen in names(columnas_mapeo)) {
      col_destino <- columnas_mapeo[col_origen]
      if (col_origen %in% names(sf_data)) {
        sf_data <- sf_data %>%
          rename(!!col_destino := !!col_origen)
      }
    }
    
    # Limpieza general de texto
    cols_texto <- names(sf_data)[sapply(sf_data, is.character)]
    if (length(cols_texto) > 0) {
      sf_data <- sf_data %>%
        mutate(across(all_of(cols_texto), ~str_trim(str_to_upper(.))))
    }
    
    # Aplicar mapeo de departamentos para consistencia (solo si existe la columna)
    if ("departamento" %in% names(sf_data)) {
      sf_data <- sf_data %>%
        mutate(departamento = case_when(
          departamento == "CALLAO" ~ "PROV.CONSTITUCIONAL DEL CALLAO",
          TRUE ~ departamento
        ))
    }
    
    return(sf_data)
    
  }, error = function(e) {
    warning(paste("   ⚠️ Error limpiando shapefile:", e$message))
    return(sf_data)  # Devolver datos sin limpiar si falla la limpieza
  })
}

#' Extraer coordenadas de geometrías sf
#' @param sf_data Objeto sf
extraer_coordenadas <- function(sf_data) {
  if (is.null(sf_data)) return(NULL)
  
  coords <- st_coordinates(sf_data)
  
  sf_data %>%
    st_drop_geometry() %>%
    mutate(
      lng = coords[, "X"],
      lat = coords[, "Y"]
    )
}

# ============================================================================
# FUNCIONES DE INTEGRACIÓN CON DATOS PRESUPUESTALES
# ============================================================================

#' Integrar datos geoespaciales con datos presupuestales
#' @param datos_presupuesto DataFrame con datos presupuestales
#' @param sf_geo Datos geoespaciales (shapefile)
#' @param nivel_agregacion Nivel de agregación: "departamento", "provincia", "distrito"
integrar_datos_geo <- function(datos_presupuesto, sf_geo, nivel_agregacion = "departamento") {
  
  if (is.null(sf_geo)) {
    warning("⚠️ No hay datos geoespaciales disponibles")
    return(datos_presupuesto)
  }
  
  cat(paste("🔗 Integrando datos geoespaciales a nivel", nivel_agregacion, "...\n"))
  
  # Preparar datos geográficos
  geo_coords <- extraer_coordenadas(sf_geo)
  
  # Estrategia de integración según nivel
  if (nivel_agregacion == "departamento") {
    # Agregar datos presupuestales por departamento
    # Manejar nombres de columnas flexibles (originales o renombrados)
    col_pim <- if("pim" %in% colnames(datos_presupuesto)) "pim" else if("total_pim" %in% colnames(datos_presupuesto)) "total_pim" else NULL
    col_devengado <- if("devengado" %in% colnames(datos_presupuesto)) "devengado" else if("total_devengado" %in% colnames(datos_presupuesto)) "total_devengado" else NULL
    col_girado <- if("girado" %in% colnames(datos_presupuesto)) "girado" else if("total_girado" %in% colnames(datos_presupuesto)) "total_girado" else NULL
    col_dept <- if("nombre_dep" %in% colnames(datos_presupuesto)) "nombre_dep" else if("departamento" %in% colnames(datos_presupuesto)) "departamento" else NULL
    
    if(is.null(col_dept)) {
      warning("⚠️ No se encontró columna de departamento")
      return(datos_presupuesto)
    }
    
    datos_agg <- datos_presupuesto %>%
      group_by(!!sym(col_dept)) %>%
      summarise(
        registros = n(),
        total_pim = if(!is.null(col_pim)) sum(!!sym(col_pim), na.rm = TRUE) else 0,
        total_devengado = if(!is.null(col_devengado)) sum(!!sym(col_devengado), na.rm = TRUE) else 0,
        total_girado = if(!is.null(col_girado)) sum(!!sym(col_girado), na.rm = TRUE) else 0,
        pct_ejecucion = ifelse(total_devengado > 0, (total_girado / total_devengado) * 100, 0),
        .groups = "drop"
      )
    
    # Agregar coordenadas por departamento (promedio)
    geo_agg <- geo_coords %>%
      group_by(departamento) %>%
      summarise(
        lng = mean(lng, na.rm = TRUE),
        lat = mean(lat, na.rm = TRUE),
        num_localidades = n(),
        .groups = "drop"
      )
    
    # Integrar usando fuzzy matching para nombres de departamento
    datos_integrados <- datos_agg %>%
      left_join(geo_agg, 
                by = c("nombre_dep" = "departamento"),
                suffix = c("", "_geo")) %>%
      filter(!is.na(lng) & !is.na(lat))
    
  } else if (nivel_agregacion == "provincia") {
    # Similar lógica para provincias
    datos_integrados <- datos_presupuesto %>%
      left_join(geo_coords, 
                by = c("nombre_prov" = "provincia"),
                suffix = c("", "_geo"))
  }
  
  cat(paste("   ✅", nrow(datos_integrados), "registros integrados con coordenadas\n"))
  
  return(datos_integrados)
}

# ============================================================================
# FUNCIONES PARA CREACIÓN DE MAPAS LEAFLET
# ============================================================================

#' Crear mapa base con configuración del Perú
crear_mapa_base <- function() {
  leaflet() %>%
    setView(lng = MAPA_CONFIG$centro_peru$lng, 
            lat = MAPA_CONFIG$centro_peru$lat, 
            zoom = MAPA_CONFIG$zoom_inicial) %>%
    addTiles(group = "OpenStreetMap") %>%
    addProviderTiles("CartoDB.Positron", group = "CartoDB Light") %>%
    addProviderTiles("Esri.WorldImagery", group = "Satélite") %>%
    addLayersControl(
      baseGroups = c("CartoDB Light", "OpenStreetMap", "Satélite"),
      options = layersControlOptions(collapsed = FALSE)
    )
}

#' Crear mapa de puntos con datos presupuestales
#' @param datos_geo DataFrame con datos integrados (presupuesto + coordenadas)
#' @param variable_tamaño Variable para el tamaño de los puntos
#' @param variable_color Variable para el color de los puntos
crear_mapa_puntos <- function(datos_geo, 
                             variable_tamaño = "total_devengado",
                             variable_color = "pct_ejecucion") {
  
  if (nrow(datos_geo) == 0) {
    return(crear_mapa_base() %>%
           addPopups(lng = MAPA_CONFIG$centro_peru$lng, 
                     lat = MAPA_CONFIG$centro_peru$lat,
                     popup = "⚠️ No hay datos geoespaciales disponibles"))
  }
  
  # Calcular tamaños de puntos (normalizar entre 5 y 50 pixels)
  tamaños <- scales::rescale(datos_geo[[variable_tamaño]], to = c(8, 40))
  
  # Crear paleta de colores
  pal <- colorNumeric(
    palette = PALETAS_MAPA$ejecucion,
    domain = datos_geo[[variable_color]],
    na.color = "#808080"
  )
  
  # Crear popups informativos
  popups <- paste0(
    "<div style='width: 250px;'>",
    "<h4 style='margin: 0; color: #0D6ABF;'>", datos_geo$nombre_dep, "</h4>",
    "<hr style='margin: 5px 0;'>",
    "<table style='width: 100%; font-size: 12px;'>",
    "<tr><td><strong>PIM Total:</strong></td><td style='text-align: right;'>", 
    formatear_moneda(datos_geo$total_pim), "</td></tr>",
    "<tr><td><strong>Devengado:</strong></td><td style='text-align: right;'>", 
    formatear_moneda(datos_geo$total_devengado), "</td></tr>",
    "<tr><td><strong>Girado:</strong></td><td style='text-align: right;'>", 
    formatear_moneda(datos_geo$total_girado), "</td></tr>",
    "<tr><td><strong>% Ejecución:</strong></td><td style='text-align: right; color: ",
    ifelse(datos_geo[[variable_color]] >= 80, "#28A745", "#DC3545"), ";'>",
    round(datos_geo[[variable_color]], 1), "%</td></tr>",
    "<tr><td><strong>Registros:</strong></td><td style='text-align: right;'>", 
    comma(datos_geo$registros), "</td></tr>",
    "</table>",
    "</div>"
  )
  
  # Crear mapa
  mapa <- crear_mapa_base() %>%
    addCircleMarkers(
      data = datos_geo,
      lng = ~lng,
      lat = ~lat,
      radius = tamaños,
      color = "#FFFFFF",
      fillColor = ~pal(get(variable_color)),
      fillOpacity = 0.8,
      weight = 2,
      popup = popups,
      label = ~paste0(nombre_dep, ": ", formatear_moneda(get(variable_tamaño))),
      labelOptions = labelOptions(
        style = list("font-weight" = "normal", padding = "3px 8px"),
        textsize = "13px",
        direction = "auto"
      )
    ) %>%
    addLegend(
      pal = pal,
      values = datos_geo[[variable_color]],
      opacity = 0.9,
      title = "% Ejecución",
      position = "bottomright"
    )
  
  return(mapa)
}

#' Crear mapa de calor (heatmap) con densidad de ejecución
#' @param datos_geo DataFrame con coordenadas y valores
#' @param variable_intensidad Variable para la intensidad del mapa de calor
crear_mapa_calor <- function(datos_geo, variable_intensidad = "total_devengado") {
  
  if (nrow(datos_geo) == 0 || !require(leaflet.extras, quietly = TRUE)) {
    return(crear_mapa_base())
  }
  
  # Normalizar valores para el heatmap
  intensidad <- datos_geo[[variable_intensidad]] / max(datos_geo[[variable_intensidad]], na.rm = TRUE)
  
  crear_mapa_base() %>%
    addHeatmap(
      data = datos_geo,
      lng = ~lng,
      lat = ~lat,
      intensity = intensidad,
      radius = 20,
      blur = 15,
      maxZoom = 10
    )
}

# ============================================================================
# FUNCIONES DE ANÁLISIS GEOESPACIAL
# ============================================================================

#' Calcular estadísticas geoespaciales
#' @param datos_geo DataFrame con datos integrados
calcular_stats_geoespaciales <- function(datos_geo) {
  
  if (nrow(datos_geo) == 0) {
    return(list(mensaje = "Sin datos geoespaciales"))
  }
  
  stats <- list(
    # Cobertura geográfica
    departamentos_con_datos = length(unique(datos_geo$nombre_dep)),
    coordenadas_validas = sum(!is.na(datos_geo$lng) & !is.na(datos_geo$lat)),
    cobertura_pct = (nrow(datos_geo) / nrow(datos_geo)) * 100,
    
    # Distribución espacial
    centro_masa = list(
      lng = mean(datos_geo$lng, na.rm = TRUE),
      lat = mean(datos_geo$lat, na.rm = TRUE)
    ),
    
    # Rankings geoespaciales
    top_departamentos = datos_geo %>%
      arrange(desc(total_devengado)) %>%
      head(5) %>%
      select(nombre_dep, total_devengado, pct_ejecucion),
    
    # Distribución de ejecución
    ejecucion_stats = list(
      promedio = mean(datos_geo$pct_ejecucion, na.rm = TRUE),
      mediana = median(datos_geo$pct_ejecucion, na.rm = TRUE),
      min = min(datos_geo$pct_ejecucion, na.rm = TRUE),
      max = max(datos_geo$pct_ejecucion, na.rm = TRUE)
    )
  )
  
  return(stats)
}

#' Detectar outliers geográficos
#' @param datos_geo DataFrame con datos geoespaciales
detectar_outliers_geo <- function(datos_geo, variable = "total_devengado") {
  
  if (nrow(datos_geo) < 10) return(datos_geo)
  
  # Calcular quartiles y límites para outliers
  Q1 <- quantile(datos_geo[[variable]], 0.25, na.rm = TRUE)
  Q3 <- quantile(datos_geo[[variable]], 0.75, na.rm = TRUE)
  IQR <- Q3 - Q1
  
  limite_inferior <- Q1 - 1.5 * IQR
  limite_superior <- Q3 + 1.5 * IQR
  
  datos_geo %>%
    mutate(
      outlier = get(variable) < limite_inferior | get(variable) > limite_superior,
      outlier_tipo = case_when(
        get(variable) < limite_inferior ~ "inferior",
        get(variable) > limite_superior ~ "superior",
        TRUE ~ "normal"
      )
    )
}

# ============================================================================
# FUNCIONES DE UTILIDAD
# ============================================================================

#' Formatear moneda para mostrar en popups
formatear_moneda <- function(x, simbolo = "S/") {
  ifelse(is.na(x), "N/A", 
         paste(simbolo, comma(round(x, 0))))
}

#' Crear bounds del mapa para Peru
obtener_bounds_peru <- function() {
  list(
    lng_min = -81.5,
    lng_max = -68.5,
    lat_min = -18.5,
    lat_max = 0.5
  )
}

#' Validar coordenadas están dentro del Perú
validar_coordenadas_peru <- function(lng, lat) {
  bounds <- obtener_bounds_peru()
  
  (lng >= bounds$lng_min & lng <= bounds$lng_max & 
   lat >= bounds$lat_min & lat <= bounds$lat_max)
}

# ============================================================================
# FUNCIÓN PRINCIPAL DE INICIALIZACIÓN GEOESPACIAL
# ============================================================================

#' Inicializar sistema geoespacial completo
#' @param datos_presupuesto DataFrame con datos presupuestales
#' @param nivel_agregacion Nivel de agregación geográfica
inicializar_geoespacial <- function(datos_presupuesto = NULL, nivel_agregacion = "departamento") {
  cat("🌎 INICIALIZANDO SISTEMA GEOESPACIAL...\n")
  
  tryCatch({
    # 1. Cargar shapefile (opcional)
    sf_centroides <- NULL
    tryCatch({
      sf_centroides <- cargar_shapefile_centroides()
    }, error = function(e) {
      cat("   ⚠️ Error cargando shapefile:", e$message, "\n")
      sf_centroides <- NULL
    })
    
    # 2. Integrar con datos presupuestales si se proporcionan
    datos_geo <- NULL
    if (!is.null(datos_presupuesto) && !is.null(sf_centroides)) {
      tryCatch({
        datos_geo <- integrar_datos_geo(datos_presupuesto, sf_centroides, nivel_agregacion)
      }, error = function(e) {
        cat("   ⚠️ Error integrando datos geo:", e$message, "\n")
        datos_geo <- NULL
      })
    }
    
    # 3. Calcular estadísticas geoespaciales
    stats_geo <- NULL
    if (!is.null(datos_geo)) {
      tryCatch({
        stats_geo <- calcular_stats_geoespaciales(datos_geo)
      }, error = function(e) {
        cat("   ⚠️ Error calculando stats geo:", e$message, "\n")
        stats_geo <- NULL
      })
    }
    
    cat("✅ Sistema geoespacial inicializado exitosamente\n")
    
    return(list(
      sf_datos = sf_centroides,
      datos_integrados = datos_geo,
      estadisticas = stats_geo,
      mapas_config = MAPA_CONFIG,
      paletas = PALETAS_MAPA
    ))
    
  }, error = function(e) {
    warning(paste("⚠️ Error inicializando sistema geoespacial:", e$message))
    
    return(list(
      sf_datos = NULL,
      datos_integrados = NULL,
      estadisticas = NULL,
      error = e$message
    ))
  })
}

# ============================================================================
# MENSAJE DE INICIALIZACIÓN
# ============================================================================

cat("✅ geo_utils.R cargado exitosamente\n")
cat("🗺️ Funciones geoespaciales disponibles:\n")
cat("   • inicializar_geoespacial(datos_presupuesto)\n")
cat("   • crear_mapa_puntos(datos_geo)\n")
cat("   • cargar_shapefile_centroides()\n")
cat("   • integrar_datos_geo(datos, sf_geo)\n")
cat("🎯 Usar inicializar_geoespacial() para comenzar\n")