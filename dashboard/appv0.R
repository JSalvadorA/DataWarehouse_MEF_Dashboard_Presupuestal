# ============================================================================
# DASHBOARD PRESUPUESTAL INTERACTIVO - DATAWAREHOUSE SUNASS
# ============================================================================
# Dashboard de análisis presupuestal con visualizaciones geoespaciales
# Integra datos del DataWarehouse con mapas interactivos
# install.packages(c(
#   "shinydashboard", "shinyWidgets", "DT",
#   "plotly", "leaflet", "sf", "dplyr",
#   "ggplot2", "scales", "readr", "shinyjs",
#   "RColorBrewer", "htmltools"
# ))
#install.packages(c("RSQLite", "sf", "RColorBrewer", "htmltools"))
#install.packages("tibble")
#shiny::runApp('C:/Jerson/SUNASS/2025/7_July/AppShiny')

# Cargar librerías principales
library(shiny)
library(shinydashboard)
library(shinyWidgets)
library(DT)
library(plotly)
library(leaflet)
library(dplyr)
library(ggplot2)
library(scales)
library(shinyjs)
library(tibble)
library(stringr)
library(readr)

# Operador de coalescencia nula
`%||%` <- function(x, y) if (is.null(x) || length(x) == 0 || (length(x) == 1 && is.na(x))) y else x

# Cargar módulos personalizados
source("data_processing.R")
source("geo_utils.R")

# ============================================================================
# CONFIGURACIÓN GLOBAL DE LA APLICACIÓN
# ============================================================================

# Configuración de tema y colores
TEMA <- list(
  primary = "#0D6ABF",
  secondary = "#00B9FF",
  success = "#28A745",
  warning = "#FFC107",
  danger = "#DC3545",
  info = "#17A2B8",
  light = "#F8F9FA",
  dark = "#343A40"
)

# CSS personalizado
css_personalizado <- paste0("
  .content-wrapper, .right-side {
    background-color: ", TEMA$light, ";
  }
  
  .main-header .navbar {
    background-color: ", TEMA$primary, " !important;
  }
  
  .main-header .logo {
    background-color: ", TEMA$dark, " !important;
    color: white !important;
    font-weight: bold;
  }
  
  .info-box {
    border-radius: 8px;
    box-shadow: 0 2px 4px rgba(0,0,0,0.1);
  }
  
  .info-box .info-box-icon {
    border-radius: 8px 0 0 8px;
  }
  
  .filtros-panel {
    background-color: white;
    border: 1px solid #dee2e6;
    border-radius: 8px;
    padding: 15px;
    margin-bottom: 15px;
    box-shadow: 0 2px 4px rgba(0,0,0,0.05);
  }
  
  .kpi-card {
    background: linear-gradient(135deg, ", TEMA$primary, ", ", TEMA$secondary, ");
    color: white;
    padding: 20px;
    border-radius: 10px;
    text-align: center;
    margin-bottom: 15px;
    box-shadow: 0 4px 8px rgba(0,0,0,0.1);
  }
  
  .kpi-value {
    font-size: 28px;
    font-weight: bold;
    margin-bottom: 5px;
  }
  
  .kpi-label {
    font-size: 14px;
    opacity: 0.9;
  }
  
  .leaflet-container {
    border-radius: 8px;
    box-shadow: 0 4px 8px rgba(0,0,0,0.1);
  }
  
  .nav-tabs-custom > .nav-tabs > li.active {
    border-top-color: ", TEMA$primary, ";
  }
  
  .btn-primary {
    background-color: ", TEMA$primary, ";
    border-color: ", TEMA$primary, ";
  }
  
  .btn-primary:hover {
    background-color: ", TEMA$dark, ";
    border-color: ", TEMA$dark, ";
  }
")

# ============================================================================
# INICIALIZACIÓN DE DATOS
# ============================================================================

# Función de inicialización con sistema geoespacial activado
inicializar_datos_completos <- function() {
  cat("🗺️ INICIANDO CON SISTEMA GEOESPACIAL ACTIVADO\n")
  
  tryCatch({
    # Cargar datos directamente sin dimensiones
    archivo_resumen <- file.path("data_shiny", "resumen_ejecutivo.csv")
    
    if (file.exists(archivo_resumen)) {
      cat("📊 Cargando datos reales...\n")
      datos <- readr::read_csv(archivo_resumen, show_col_types = FALSE) %>%
        rename_with(~ case_when(
          .x == "total_pia" ~ "pia",
          .x == "total_pim" ~ "pim",
          .x == "total_devengado" ~ "devengado", 
          .x == "total_girado" ~ "girado",
          .x == "departamento" ~ "nombre_dep",
          TRUE ~ .x
        )) %>%
        mutate(
          fuente_datos = case_when(
            str_detect(toupper(sector), "REGIONAL") ~ "GR",
            TRUE ~ "GL"
          ),
          total_devengado = devengado
        )
      cat("✅ Datos reales:", nrow(datos), "registros\n")
      
      # Inicializar sistema geoespacial con datos reales
      cat("🗺️ Inicializando sistema geoespacial...\n")
      sistema_geo <- inicializar_geoespacial(datos, "departamento")
      
      if (!is.null(sistema_geo$datos_integrados)) {
        cat("✅ Sistema geoespacial activado exitosamente\n")
        estado <- "success_geo"
      } else {
        cat("⚠️ Sistema geoespacial parcial - usando datos sin coordenadas\n")
        estado <- "partial_geo"
      }
      
    } else {
      cat("📝 Usando datos demo\n")
      datos <- crear_datos_demo_presupuesto()
      sistema_geo <- inicializar_geoespacial(datos, "departamento")
      estado <- "demo_geo"
    }
    
    return(list(
      datos_base = list(),
      datos_demo = datos,
      sistema_geo = sistema_geo,
      estado = estado
    ))
    
  }, error = function(e) {
    cat("❌ Error en inicialización:", e$message, "\n")
    cat("🔄 Volviendo a modo de emergencia...\n")
    
    # Fallback a modo emergency si falla el geoespacial
    tryCatch({
      archivo_resumen <- file.path("data_shiny", "resumen_ejecutivo.csv")
      if (file.exists(archivo_resumen)) {
        datos <- readr::read_csv(archivo_resumen, show_col_types = FALSE) %>%
          rename_with(~ case_when(
            .x == "total_pia" ~ "pia",
            .x == "total_pim" ~ "pim",
            .x == "total_devengado" ~ "devengado", 
            .x == "total_girado" ~ "girado",
            .x == "departamento" ~ "nombre_dep",
            TRUE ~ .x
          )) %>%
          mutate(
            fuente_datos = case_when(
              str_detect(toupper(sector), "REGIONAL") ~ "GR",
              TRUE ~ "GL"
            ),
            total_devengado = devengado
          )
      } else {
        datos <- crear_datos_demo_basico()
      }
      
      return(list(
        datos_base = NULL,
        datos_demo = datos,
        sistema_geo = list(error = TRUE, message = e$message),
        estado = "emergency",
        error = e$message
      ))
    }, error = function(e2) {
      return(list(
        datos_base = NULL,
        datos_demo = crear_datos_demo_basico(),
        sistema_geo = NULL,
        error = paste("Error doble:", e$message, "|", e2$message),
        estado = "critical_error"
      ))
    })
  })
}

# Función para crear datos demo mientras se resuelve la exportación
crear_datos_demo_presupuesto <- function() {
  # Datos demo basados en estructura real del DW
  departamentos <- c("LIMA", "CUSCO", "AREQUIPA", "LA LIBERTAD", "PIURA", 
                     "JUNIN", "CAJAMARCA", "ANCASH", "HUANUCO", "ICA",
                     "LORETO", "LAMBAYEQUE", "PUNO", "SAN MARTIN", "UCAYALI")
  
  programas <- c("0090 - LOGROS DE APRENDIZAJE", "9001 - ACCIONES CENTRALES", 
                 "9002 - ASIGNACIONES PRESUPUESTARIAS", "0106 - INCLUSION SOCIAL",
                 "0001 - NUTRICION", "0002 - SALUD MATERNO NEONATAL")
  
  set.seed(2023)
  n_registros <- 150
  
  datos_demo <- data.frame(
    nombre_dep = sample(departamentos, n_registros, replace = TRUE),
    ano_eje = 2023,
    mes = sample(1:12, n_registros, replace = TRUE),
    cod_programa = sample(c("0090", "9001", "9002", "0106", "0001", "0002"), n_registros, replace = TRUE),
    desc_programa = sample(programas, n_registros, replace = TRUE),
    pia = round(runif(n_registros, 50000, 5000000), 2),
    pim = round(runif(n_registros, 60000, 6000000), 2),
    devengado = round(runif(n_registros, 40000, 4500000), 2),
    girado = round(runif(n_registros, 35000, 4000000), 2),
    fuente_datos = sample(c("GL", "GR"), n_registros, replace = TRUE)
  ) %>%
    mutate(
      pct_ejecucion = round((girado / devengado) * 100, 1),
      total_pim = pim,
      total_devengado = devengado,
      total_girado = girado,
      registros = 1
    ) %>%
    filter(!is.na(pct_ejecucion) & pct_ejecucion <= 120)  # Filtrar valores anómalos
  
  return(datos_demo)
}

# Datos demo básico en caso de error total
crear_datos_demo_basico <- function() {
  data.frame(
    nombre_dep = c("LIMA", "CUSCO", "AREQUIPA"),
    total_devengado = c(1000000, 800000, 600000),
    pct_ejecucion = c(85, 78, 92),
    registros = c(100, 80, 60),
    stringsAsFactors = FALSE
  )
}

# ============================================================================
# INTERFAZ DE USUARIO (UI)
# ============================================================================

ui <- dashboardPage(
  skin = "blue",
  
  # Header
  dashboardHeader(
    title = "📊 Dashboard Presupuestal SUNASS",
    titleWidth = 350
  ),
  
  # Sidebar
  dashboardSidebar(
    width = 280,
    sidebarMenu(
      menuItem("🏠 Resumen Ejecutivo", tabName = "resumen", icon = icon("chart-line")),
      menuItem("🗺️ Análisis Geográfico", tabName = "mapa", icon = icon("map")),
      menuItem("📈 Análisis Temporal", tabName = "temporal", icon = icon("calendar")),
      menuItem("📋 Programas Presupuestales", tabName = "programas", icon = icon("list")),
      menuItem("📊 Reportes Detallados", tabName = "reportes", icon = icon("table")),
      menuItem("⚙️ Configuración", tabName = "config")
    ),
    
    hr(),
    
    # Panel de filtros globales
    div(class = "filtros-panel",
        h4("🔍 Filtros Globales", style = "color: #0D6ABF; margin-top: 0;"),
        
        selectInput("filtro_ano", "Año:",
                    choices = list("2023" = 2023),
                    selected = 2023),
        
        selectInput("filtro_departamento", "Departamento:",
                    choices = list("Todos" = "todos"),
                    selected = "todos"),
        
        selectInput("filtro_programa", "Programa:",
                    choices = list("Todos" = "todos"),
                    selected = "todos"),
        
        actionButton("aplicar_filtros", "🔄 Aplicar Filtros", 
                     class = "btn-primary btn-block"),
        
        br(),
        
        actionButton("reset_filtros", "🧹 Limpiar", 
                     class = "btn-secondary btn-block")
    )
  ),
  
  # Body
  dashboardBody(
    useShinyjs(),
    tags$head(tags$style(HTML(css_personalizado))),
    
    tabItems(
      
      # ==================== PESTAÑA 1: RESUMEN EJECUTIVO ====================
      tabItem(tabName = "resumen",
              fluidRow(
                # KPIs principales
                column(3,
                       div(class = "kpi-card",
                           div(class = "kpi-value", textOutput("kpi_total_devengado")),
                           div(class = "kpi-label", "Total Devengado")
                       )
                ),
                column(3,
                       div(class = "kpi-card",
                           div(class = "kpi-value", textOutput("kpi_pct_ejecucion")),
                           div(class = "kpi-label", "% Ejecución")
                       )
                ),
                column(3,
                       div(class = "kpi-card",
                           div(class = "kpi-value", textOutput("kpi_departamentos")),
                           div(class = "kpi-label", "Departamentos")
                       )
                ),
                column(3,
                       div(class = "kpi-card",
                           div(class = "kpi-value", textOutput("kpi_programas")),
                           div(class = "kpi-label", "Programas")
                       )
                )
              ),
              
              fluidRow(
                # Gráfico de barras - Top departamentos
                column(6,
                       box(title = "🏆 Top 10 Departamentos por Devengado", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           plotlyOutput("grafico_top_departamentos", height = "400px")
                       )
                ),
                
                # Gráfico circular - Distribución por fuente
                column(6,
                       box(title = "📊 Distribución por Tipo de Gobierno", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           plotlyOutput("grafico_distribucion_fuente", height = "400px")
                       )
                )
              ),
              
              fluidRow(
                # Tabla resumen
                column(12,
                       box(title = "📋 Resumen por Departamento", 
                           status = "primary", solidHeader = TRUE, width = NULL, 
                           collapsible = TRUE,
                           DT::dataTableOutput("tabla_resumen_departamentos")
                       )
                )
              )
      ),
      
      # ==================== PESTAÑA 2: ANÁLISIS GEOGRÁFICO ====================
      tabItem(tabName = "mapa",
              fluidRow(
                # Controles del mapa
                column(3,
                       box(title = "🎛️ Controles de Visualización", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           
                           radioButtons("tipo_mapa", "Tipo de Visualización:",
                                        choices = list(
                                          "Puntos proporcionales" = "puntos",
                                          "Mapa de calor" = "calor"
                                        ),
                                        selected = "puntos"),
                           
                           selectInput("variable_mapa", "Variable a mostrar:",
                                       choices = list(
                                         "Total Devengado" = "total_devengado",
                                         "% Ejecución" = "pct_ejecucion",
                                         "Total PIM" = "total_pim"
                                       ),
                                       selected = "total_devengado"),
                           
                           hr(),
                           
                           h5("📊 Estadísticas del Mapa"),
                           verbatimTextOutput("stats_mapa", placeholder = TRUE)
                       )
                ),
                
                # Mapa principal
                column(9,
                       box(title = "🗺️ Mapa Interactivo de Ejecución Presupuestal", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           leafletOutput("mapa_principal", height = "600px")
                       )
                )
              ),
              
              fluidRow(
                # Ranking geográfico
                column(12,
                       box(title = "🎯 Análisis Geográfico Detallado", 
                           status = "info", solidHeader = TRUE, width = NULL,
                           
                           tabsetPanel(
                             tabPanel("📊 Ranking Regional", 
                                      DT::dataTableOutput("tabla_ranking_regional")),
                             tabPanel("🔍 Outliers Geográficos", 
                                      DT::dataTableOutput("tabla_outliers_geo")),
                             tabPanel("📈 Correlaciones Espaciales", 
                                      plotlyOutput("grafico_correlaciones_espaciales"))
                           )
                       )
                )
              )
      ),
      
      # ==================== PESTAÑA 3: ANÁLISIS TEMPORAL ====================
      tabItem(tabName = "temporal",
              fluidRow(
                column(12,
                       box(title = "📅 Evolución Temporal de la Ejecución", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           plotlyOutput("grafico_evolucion_temporal", height = "400px")
                       )
                )
              ),
              
              fluidRow(
                column(6,
                       box(title = "📊 Ejecución por Trimestre", 
                           status = "success", solidHeader = TRUE, width = NULL,
                           plotlyOutput("grafico_trimestral", height = "350px")
                       )
                ),
                column(6,
                       box(title = "📈 Comparativo Mensual", 
                           status = "warning", solidHeader = TRUE, width = NULL,
                           plotlyOutput("grafico_comparativo_mensual", height = "350px")
                       )
                )
              )
      ),
      
      # ==================== PESTAÑA 4: PROGRAMAS PRESUPUESTALES ====================
      tabItem(tabName = "programas",
              fluidRow(
                column(12,
                       box(title = "🎯 Análisis de Programas Presupuestales", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           
                           tabsetPanel(
                             tabPanel("📊 Top Programas", 
                                      plotlyOutput("grafico_top_programas", height = "500px")),
                             tabPanel("📋 Tabla Detallada", 
                                      DT::dataTableOutput("tabla_detalle_programas")),
                             tabPanel("🔍 Análisis de Eficiencia", 
                                      plotlyOutput("grafico_eficiencia_programas", height = "400px"))
                           )
                       )
                )
              )
      ),
      
      # ==================== PESTAÑA 5: REPORTES DETALLADOS ====================
      tabItem(tabName = "reportes",
              fluidRow(
                column(12,
                       box(title = "📋 Reportes Detallados", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           
                           fluidRow(
                             column(3,
                                    downloadButton("descargar_excel", "📥 Descargar Excel", 
                                                   class = "btn-success btn-block")),
                             column(3,
                                    downloadButton("descargar_csv", "📄 Descargar CSV", 
                                                   class = "btn-info btn-block")),
                             column(3,
                                    actionButton("generar_reporte", "📊 Generar Reporte", 
                                                 class = "btn-warning btn-block")),
                             column(3,
                                    actionButton("actualizar_datos", "🔄 Actualizar", 
                                                 class = "btn-primary btn-block"))
                           ),
                           
                           hr(),
                           
                           DT::dataTableOutput("tabla_reporte_completo")
                       )
                )
              )
      ),
      
      # ==================== PESTAÑA 6: CONFIGURACIÓN ====================
      tabItem(tabName = "config",
              fluidRow(
                column(6,
                       box(title = "⚙️ Configuración del Dashboard", 
                           status = "primary", solidHeader = TRUE, width = NULL,
                           
                           h4("📊 Estado de Datos"),
                           verbatimTextOutput("estado_datos"),
                           
                           h4("🗄️ Información de la Base de Datos"),
                           verbatimTextOutput("info_database"),
                           
                           h4("🔧 Opciones"),
                           checkboxInput("debug_mode", "Modo Debug", FALSE),
                           checkboxInput("auto_refresh", "Auto-actualización", TRUE),
                           numericInput("refresh_interval", "Intervalo (minutos):", 5, min = 1, max = 60)
                       )
                ),
                
                column(6,
                       box(title = "📈 Estadísticas del Sistema", 
                           status = "info", solidHeader = TRUE, width = NULL,
                           
                           h4("💾 Uso de Memoria"),
                           verbatimTextOutput("memoria_sistema"),
                           
                           h4("⏱️ Tiempo de Carga"),
                           verbatimTextOutput("tiempo_carga"),
                           
                           h4("🔍 Log de Actividad"),
                           verbatimTextOutput("log_actividad")
                       )
                )
              )
      )
    )
  )
)

# ============================================================================
# LÓGICA DEL SERVIDOR
# ============================================================================

server <- function(input, output, session) {
  
  # ==================== INICIALIZACIÓN ====================
  
  # Cargar datos al iniciar
  datos_globales <- reactiveValues()
  
  observe({
    # Mostrar mensaje de carga
    showNotification("🔄 Cargando datos del dashboard...", 
                     type = "message", duration = 3)
    
    # Inicializar datos
    datos_completos <- inicializar_datos_completos()
    
    # Asignar a valores reactivos
    datos_globales$base <- datos_completos$datos_base
    datos_globales$demo <- datos_completos$datos_demo
    datos_globales$geo <- datos_completos$sistema_geo
    datos_globales$estado <- datos_completos$estado
    
    # Actualizar opciones de filtros
    if (!is.null(datos_globales$demo)) {
      updateSelectInput(session, "filtro_departamento",
                        choices = c("Todos" = "todos", 
                                    setNames(sort(unique(datos_globales$demo$nombre_dep)),
                                             sort(unique(datos_globales$demo$nombre_dep)))))
      
      updateSelectInput(session, "filtro_programa",
                        choices = c("Todos" = "todos",
                                    setNames(sort(unique(datos_globales$demo$cod_programa)),
                                             sort(unique(datos_globales$demo$desc_programa)))))
    }
    
    # Notificación de éxito/error
    if (datos_completos$estado == "success_geo") {
      showNotification("✅ Datos y sistema geoespacial cargados exitosamente", 
                       type = "message", duration = 2)
    } else if (datos_completos$estado == "partial_geo") {
      showNotification("⚠️ Datos cargados - sistema geoespacial parcial", 
                       type = "warning", duration = 4)
    } else if (datos_completos$estado == "demo_geo") {
      showNotification("📝 Usando datos demo con sistema geoespacial", 
                       type = "message", duration = 3)
    } else if (datos_completos$estado == "emergency") {
      showNotification("⚠️ Modo emergency - funcionalidad geoespacial limitada", 
                       type = "warning", duration = 5)
    } else {
      showNotification("❌ Error crítico en la carga de datos", 
                       type = "error", duration = 8)
    }
  })
  
  # ==================== DATOS REACTIVOS FILTRADOS ====================
  
  datos_filtrados <- reactive({
    req(datos_globales$demo)
    
    datos <- datos_globales$demo
    
    # Aplicar filtros
    if (input$filtro_departamento != "todos") {
      datos <- datos %>% filter(nombre_dep == input$filtro_departamento)
    }
    
    if (input$filtro_programa != "todos") {
      datos <- datos %>% filter(cod_programa == input$filtro_programa)
    }
    
    return(datos)
  })
  
  # ==================== OUTPUTS RESUMEN EJECUTIVO ====================
  
  # KPIs principales
  output$kpi_total_devengado <- renderText({
    req(datos_filtrados())
    total <- sum(datos_filtrados()$devengado, na.rm = TRUE)
    paste0("S/ ", comma(total/1e6, accuracy = 0.1), "M")
  })
  
  output$kpi_pct_ejecucion <- renderText({
    req(datos_filtrados())
    pct <- mean(datos_filtrados()$pct_ejecucion, na.rm = TRUE)
    paste0(round(pct, 1), "%")
  })
  
  output$kpi_departamentos <- renderText({
    req(datos_filtrados())
    n_distinct(datos_filtrados()$nombre_dep, na.rm = TRUE)
  })
  
  output$kpi_programas <- renderText({
    req(datos_filtrados())
    n_distinct(datos_filtrados()$cod_programa, na.rm = TRUE)
  })
  
  # Gráfico top departamentos
  output$grafico_top_departamentos <- renderPlotly({
    req(datos_filtrados())
    
    datos_agg <- datos_filtrados() %>%
      group_by(nombre_dep) %>%
      summarise(total_devengado = sum(devengado, na.rm = TRUE), .groups = "drop") %>%
      arrange(desc(total_devengado)) %>%
      head(10)
    
    p <- ggplot(datos_agg, aes(x = reorder(nombre_dep, total_devengado), 
                               y = total_devengado/1e6)) +
      geom_col(fill = TEMA$primary, alpha = 0.8) +
      coord_flip() +
      labs(x = "Departamento", y = "Devengado (Millones S/)", title = "") +
      theme_minimal() +
      theme(
        plot.title = element_text(color = TEMA$primary, size = 14, face = "bold"),
        axis.text = element_text(size = 10)
      )
    
    ggplotly(p, tooltip = c("x", "y"))
  })
  
  # Gráfico distribución por fuente
  output$grafico_distribucion_fuente <- renderPlotly({
    req(datos_filtrados())
    
    datos_agg <- datos_filtrados() %>%
      group_by(fuente_datos) %>%
      summarise(total = sum(devengado, na.rm = TRUE), .groups = "drop") %>%
      mutate(
        porcentaje = (total / sum(total)) * 100,
        etiqueta = case_when(
          fuente_datos == "GL" ~ "Gobiernos Locales",
          fuente_datos == "GR" ~ "Gobiernos Regionales",
          TRUE ~ fuente_datos
        )
      )
    
    p <- plot_ly(datos_agg, labels = ~etiqueta, values = ~porcentaje, type = 'pie',
                 textposition = 'inside', textinfo = 'label+percent',
                 marker = list(colors = c(TEMA$primary, TEMA$secondary)))
    
    p
  })
  
  # Tabla resumen departamentos
  output$tabla_resumen_departamentos <- DT::renderDataTable({
    req(datos_filtrados())
    
    tabla_datos <- datos_filtrados() %>%
      group_by(nombre_dep) %>%
      summarise(
        Registros = n(),
        `PIM Total` = sum(pim, na.rm = TRUE),
        `Devengado Total` = sum(devengado, na.rm = TRUE),
        `Girado Total` = sum(girado, na.rm = TRUE),
        `% Ejecución` = round(mean(pct_ejecucion, na.rm = TRUE), 1),
        .groups = "drop"
      ) %>%
      arrange(desc(`Devengado Total`))
    
    DT::datatable(tabla_datos, 
                  options = list(pageLength = 10, scrollX = TRUE),
                  rownames = FALSE) %>%
      DT::formatCurrency(c("PIM Total", "Devengado Total", "Girado Total"), 
                         currency = "S/ ", digits = 0)
  })
  
  # ==================== OUTPUTS MAPA ====================
  
  # Datos geoespaciales reactivos
  datos_geo_reactivos <- reactive({
    req(datos_filtrados())
    
    # Verificar si hay datos geoespaciales reales disponibles
    if (!is.null(datos_globales$geo$datos_integrados) && nrow(datos_globales$geo$datos_integrados) > 0) {
      cat("\ud83d\uddfa\ufe0f Usando datos geoespaciales reales integrados\n")
      
      # Aplicar filtros a los datos geoespaciales reales
      datos_geo_base <- datos_globales$geo$datos_integrados
      
      # Filtrar por departamento si está seleccionado
      if (!is.null(input$filtro_departamento) && input$filtro_departamento != "todos") {
        datos_geo_filtrados <- datos_geo_base %>%
          filter(nombre_dep == input$filtro_departamento)
      } else {
        datos_geo_filtrados <- datos_geo_base
      }
      
      return(datos_geo_filtrados)
      
    } else {
      cat("\u26a0\ufe0f Fallback: usando coordenadas demo\n")
      
      # Fallback: Simular integración con coordenadas demo
      datos_agg <- datos_filtrados() %>%
        group_by(nombre_dep) %>%
        summarise(
          registros = n(),
          total_pim = sum(pim, na.rm = TRUE),
          total_devengado = sum(devengado, na.rm = TRUE),
          total_girado = sum(girado, na.rm = TRUE),
          pct_ejecucion = mean(pct_ejecucion, na.rm = TRUE),
          .groups = "drop"
        )
      
      # Coordenadas demo de capitales departamentales principales
      coords_demo <- data.frame(
        nombre_dep = c("LIMA", "CUSCO", "AREQUIPA", "LA LIBERTAD", "PIURA", 
                       "JUNIN", "CAJAMARCA", "ANCASH", "HUANUCO", "ICA",
                       "LORETO", "LAMBAYEQUE", "PUNO", "SAN MARTIN", "UCAYALI"),
        lng = c(-77.0428, -71.9675, -71.5430, -79.0292, -80.6324,
                -75.2049, -78.5146, -77.5286, -76.2422, -75.7286,
                -73.2516, -79.9070, -70.0199, -76.9703, -74.5539),
        lat = c(-12.0464, -13.5319, -16.4090, -8.1116, -5.1945,
                -11.1581, -7.1561, -9.5260, -9.9301, -14.0624,
                -3.7437, -6.7011, -15.8422, -6.4869, -8.3791)
      )
      
      # Integrar datos agregados con coordenadas
      datos_integrados <- datos_agg %>%
        left_join(coords_demo, by = "nombre_dep") %>%
        filter(!is.na(lng) & !is.na(lat))
      
      return(datos_integrados)
    }
  })
  
  # Mapa principal con sistema geoespacial activado
  output$mapa_principal <- renderLeaflet({
    datos_mapa <- datos_geo_reactivos()
    
    if (is.null(datos_mapa) || nrow(datos_mapa) == 0) {
      # Mapa básico si no hay datos
      return(
        leaflet() %>%
          addTiles() %>%
          addMarkers(lng = -75.0152, lat = -9.19, 
                     popup = "⚠️ No hay datos geográficos disponibles<br/>Verifica los filtros aplicados") %>%
          setView(lng = -75.0152, lat = -9.19, zoom = 6)
      )
    }
    
    # Verificar si tenemos datos geoespaciales reales
    if (!is.null(datos_globales$geo$datos_integrados) && nrow(datos_globales$geo$datos_integrados) > 0) {
      cat("✅ Usando datos geoespaciales reales\n")
      # Continuar con el código de mapa básico pero con datos reales
    } else {
      cat("ℹ️ Usando datos demo para el mapa\n")
    }
    
    # Mapa básico con puntos simples (fallback)
    cat("🔄 Usando mapa básico con puntos simples\n")
    
    # Calcular tamaños de puntos
    variable_mapa <- input$variable_mapa %||% "total_devengado"
    tamanios <- scales::rescale(datos_mapa[[variable_mapa]], to = c(8, 30))
    
    # Crear paleta de colores para % ejecución
    pal <- colorNumeric(
      palette = c("#FFF5F0", "#FD6A02", "#BD0026"),
      domain = datos_mapa$pct_ejecucion,
      na.color = "#808080"
    )
    
    # Crear popups informativos
    popups <- paste0(
      "<div style='width: 200px;'>",
      "<h4 style='margin: 0; color: #0D6ABF;'>", datos_mapa$nombre_dep, "</h4>",
      "<hr style='margin: 5px 0;'>",
      "<strong>Devengado:</strong> S/ ", scales::comma(datos_mapa$total_devengado), "<br/>",
      "<strong>% Ejecución:</strong> ", round(datos_mapa$pct_ejecucion, 1), "%<br/>",
      "<strong>Registros:</strong> ", scales::comma(datos_mapa$registros),
      "</div>"
    )
    
    leaflet(datos_mapa) %>%
      addTiles() %>%
      addProviderTiles("CartoDB.Positron", group = "CartoDB Light") %>%
      addCircleMarkers(
        lng = ~lng,
        lat = ~lat,
        radius = tamanios,
        color = "#FFFFFF",
        fillColor = ~pal(pct_ejecucion),
        fillOpacity = 0.8,
        weight = 2,
        popup = popups,
        label = ~paste0(nombre_dep, ": S/ ", scales::comma(get(variable_mapa))),
        labelOptions = labelOptions(
          style = list("font-weight" = "normal", padding = "3px 8px"),
          textsize = "13px",
          direction = "auto"
        )
      ) %>%
      addLegend(
        pal = pal,
        values = ~pct_ejecucion,
        opacity = 0.9,
        title = "% Ejecución",
        position = "bottomright"
      ) %>%
      addLayersControl(
        baseGroups = c("OpenStreetMap", "CartoDB Light"),
        options = layersControlOptions(collapsed = FALSE)
      ) %>%
      setView(lng = -75.0152, lat = -9.19, zoom = 6)
  })
  
  # Estadísticas del mapa
  output$stats_mapa <- renderText({
    datos_mapa <- datos_geo_reactivos()
    
    if (is.null(datos_mapa) || nrow(datos_mapa) == 0) {
      return("⚠️ Sin datos para mostrar\n🔍 Ajusta los filtros")
    }
    
    # Verificar si tenemos sistema geoespacial completo
    if (!is.null(datos_globales$geo$estadisticas)) {
      stats <- datos_globales$geo$estadisticas
      paste0(
        "✅ Sistema Geoespacial ACTIVO\n",
        "🌍 Departamentos: ", stats$departamentos_con_datos, "\n",
        "📍 Coordenadas válidas: ", stats$coordenadas_validas, "\n",
        "📊 Cobertura: ", round(stats$cobertura_pct, 1), "%\n",
        "📈 % Ejecución promedio: ", round(stats$ejecucion_stats$promedio, 1), "%"
      )
    } else {
      # Estadísticas básicas de los datos filtrados
      total_devengado <- sum(datos_mapa$total_devengado, na.rm = TRUE)
      pct_promedio <- mean(datos_mapa$pct_ejecucion, na.rm = TRUE)
      
      paste0(
        "🗺️ Mapa Básico ACTIVO\n",
        "🌍 Departamentos: ", nrow(datos_mapa), "\n",
        "💰 Total Devengado: S/ ", scales::comma(total_devengado/1e6, accuracy = 0.1), "M\n",
        "📈 % Ejecución Promedio: ", round(pct_promedio, 1), "%"
      )
    }
  })
  
  # ==================== OTROS OUTPUTS ====================
  
  # Estado de datos en configuración
  output$estado_datos <- renderText({
    if (!is.null(datos_globales$estado)) {
      estado_base <- switch(datos_globales$estado,
                            "success_geo" = "✅ SISTEMA COMPLETO ACTIVO\n🗺️ Sistema geoespacial: OPERATIVO\n📊 Datos reales integrados\nFuente: resumen_ejecutivo.csv + shapefile",
                            
                            "partial_geo" = "🔄 SISTEMA PARCIAL ACTIVO\n⚠️ Sistema geoespacial: PARCIAL\n📊 Datos reales disponibles\nFuente: resumen_ejecutivo.csv",
                            
                            "demo_geo" = "📝 MODO DEMO CON GEOESPACIAL\n🗺️ Sistema geoespacial: DEMO\n🎯 Datos de prueba integrados\nFuente: Datos generados",
                            
                            "emergency" = "🎯 MODO EMERGENCY\n⚠️ Sistema geoespacial: DESACTIVADO\n📊 Funcionalidad básica operativa\nRazón: Error en inicialización geo",
                            
                            "critical_error" = "❌ ERROR CRÍTICO\n🚫 Sistema comprometido\n🔄 Reiniciar aplicación requerido",
                            
                            "🔄 Estado desconocido"
      )
      
      # Añadir información adicional del sistema geoespacial
      if (!is.null(datos_globales$geo$estadisticas)) {
        estado_base <- paste0(
          estado_base, "\n\n🔍 DETALLES GEOESPACIALES:\n",
          "Departamentos con datos: ", datos_globales$geo$estadisticas$departamentos_con_datos, "\n",
          "Coordenadas válidas: ", datos_globales$geo$estadisticas$coordenadas_validas
        )
      }
      
      return(estado_base)
      
    } else {
      "🔄 Inicializando sistema..."
    }
  })
  
  # Información de base de datos
  output$info_database <- renderText({
    if (!is.null(datos_globales$base$metadata)) {
      metadata <- datos_globales$base$metadata
      paste0(
        "Registros totales: ", comma(metadata$total_registros), "\n",
        "Fecha exportación: ", metadata$fecha_exportacion, "\n",
        "Tablas: ", length(metadata$tablas)
      )
    } else {
      "Metadata no disponible"
    }
  })
  
  # ==================== TABLAS GEOESPACIALES ====================
  
  # Tabla ranking regional
  output$tabla_ranking_regional <- DT::renderDataTable({
    datos_mapa <- datos_geo_reactivos()
    
    if (is.null(datos_mapa) || nrow(datos_mapa) == 0) {
      return(data.frame(
        Mensaje = "No hay datos geoespaciales para mostrar"
      ))
    }
    
    tabla_ranking <- datos_mapa %>%
      arrange(desc(total_devengado)) %>%
      select(
        Departamento = nombre_dep,
        `Devengado (S/)` = total_devengado,
        `% Ejecución` = pct_ejecucion,
        Registros = registros
      ) %>%
      mutate(
        `Ranking` = row_number(),
        `% Ejecución` = round(`% Ejecución`, 1)
      ) %>%
      select(Ranking, everything())
    
    DT::datatable(tabla_ranking, 
                  options = list(pageLength = 15, scrollX = TRUE),
                  rownames = FALSE) %>%
      DT::formatCurrency("Devengado (S/)", currency = "S/ ", digits = 0) %>%
      DT::formatStyle(
        "% Ejecución",
        backgroundColor = styleInterval(
          cuts = c(70, 85),
          values = c("#ffcccc", "#ffffcc", "#ccffcc")
        )
      )
  })
  
  # Tabla outliers geográficos
  output$tabla_outliers_geo <- DT::renderDataTable({
    datos_mapa <- datos_geo_reactivos()
    
    if (is.null(datos_mapa) || nrow(datos_mapa) == 0 || nrow(datos_mapa) < 10) {
      return(data.frame(
        Mensaje = "Datos insuficientes para análisis de outliers (mínimo 10 registros)"
      ))
    }
    
    tryCatch({
      # Cálculo básico de outliers
      Q1 <- quantile(datos_mapa$total_devengado, 0.25, na.rm = TRUE)
      Q3 <- quantile(datos_mapa$total_devengado, 0.75, na.rm = TRUE)
      IQR <- Q3 - Q1
      limite_inferior <- Q1 - 1.5 * IQR
      limite_superior <- Q3 + 1.5 * IQR
      
      outliers <- datos_mapa %>%
        mutate(
          outlier = total_devengado < limite_inferior | total_devengado > limite_superior,
          outlier_tipo = case_when(
            total_devengado < limite_inferior ~ "inferior",
            total_devengado > limite_superior ~ "superior",
            TRUE ~ "normal"
          )
        )
      
      tabla_outliers <- outliers %>%
        filter(outlier == TRUE) %>%
        arrange(desc(total_devengado)) %>%
        select(
          Departamento = nombre_dep,
          `Devengado (S/)` = total_devengado,
          `% Ejecución` = pct_ejecucion,
          `Tipo Outlier` = outlier_tipo
        ) %>%
        mutate(
          `% Ejecución` = round(`% Ejecución`, 1),
          `Tipo Outlier` = case_when(
            `Tipo Outlier` == "superior" ~ "Alto",
            `Tipo Outlier` == "inferior" ~ "Bajo",
            TRUE ~ `Tipo Outlier`
          )
        )
      
      if (nrow(tabla_outliers) == 0) {
        return(data.frame(
          Mensaje = "No se detectaron outliers geográficos significativos"
        ))
      }
      
      DT::datatable(tabla_outliers, 
                    options = list(pageLength = 10, scrollX = TRUE),
                    rownames = FALSE) %>%
        DT::formatCurrency("`Devengado (S/)`", currency = "S/ ", digits = 0) %>%
        DT::formatStyle(
          "`Tipo Outlier`",
          backgroundColor = styleEqual(
            c("Alto", "Bajo"),
            c("#ffe6e6", "#e6f3ff")
          )
        )
      
    }, error = function(e) {
      return(data.frame(
        Error = paste("Error calculando outliers:", e$message)
      ))
    })
  })
  
  # Gráfico de correlaciones espaciales
  output$grafico_correlaciones_espaciales <- renderPlotly({
    datos_mapa <- datos_geo_reactivos()
    
    if (is.null(datos_mapa) || nrow(datos_mapa) < 5) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "Datos insuficientes para correlaciones espaciales", 
                 size = 5, color = TEMA$gris) +
        xlim(0, 1) + ylim(0, 1) +
        theme_void()
      
      return(ggplotly(p))
    }
    
    p <- ggplot(datos_mapa, aes(x = total_devengado/1e6, y = pct_ejecucion)) +
      geom_point(aes(size = registros), color = TEMA$primary, alpha = 0.7) +
      geom_smooth(method = "lm", color = TEMA$secondary, se = TRUE, alpha = 0.3) +
      labs(
        title = "Correlación Devengado vs % Ejecución",
        x = "Total Devengado (Millones S/)",
        y = "% Ejecución",
        size = "Registros"
      ) +
      theme_minimal() +
      theme(
        plot.title = element_text(color = TEMA$primary, size = 14, face = "bold"),
        axis.title = element_text(color = TEMA$dark),
        legend.title = element_text(color = TEMA$primary)
      )
    
    ggplotly(p, tooltip = c("x", "y", "size")) %>%
      layout(
        font = list(family = "Arial", size = 12),
        plot_bgcolor = 'rgba(0,0,0,0)',
        paper_bgcolor = 'rgba(0,0,0,0)'
      )
  })
  
  # ==================== OUTPUTS ANÁLISIS TEMPORAL ====================
  
  # Evolución temporal
  output$grafico_evolucion_temporal <- renderPlotly({
    req(datos_filtrados())
    
    # Verificar si hay columnas de tiempo
    if (!all(c("mes", "ano_eje") %in% names(datos_filtrados()))) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "Datos de tiempo no disponibles", 
                 size = 5, color = TEMA$gris) +
        xlim(0, 1) + ylim(0, 1) +
        theme_void()
      return(ggplotly(p))
    }
    
    datos_tiempo <- datos_filtrados() %>%
      group_by(ano_eje, mes) %>%
      summarise(
        total_devengado = sum(devengado, na.rm = TRUE),
        total_girado = sum(girado, na.rm = TRUE),
        .groups = "drop"
      ) %>%
      arrange(ano_eje, mes) %>%
      mutate(
        fecha = as.Date(paste(ano_eje, mes, "01", sep = "-")),
        devengado_acum = cumsum(total_devengado),
        girado_acum = cumsum(total_girado)
      )
    
    if (nrow(datos_tiempo) == 0) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "No hay datos temporales para mostrar", 
                 size = 5, color = TEMA$gris) +
        theme_void()
      return(ggplotly(p))
    }
    
    p <- ggplot(datos_tiempo, aes(x = fecha)) +
      geom_line(aes(y = total_devengado/1e6, color = "Devengado"), size = 1.2) +
      geom_line(aes(y = total_girado/1e6, color = "Girado"), size = 1.2) +
      scale_color_manual(values = c("Devengado" = TEMA$primary, "Girado" = TEMA$success)) +
      labs(
        title = "Evolución Temporal del Presupuesto",
        x = "Fecha",
        y = "Millones de Soles",
        color = "Tipo"
      ) +
      theme_minimal() +
      theme(
        plot.title = element_text(color = TEMA$primary, size = 14, face = "bold"),
        axis.title = element_text(color = TEMA$dark),
        legend.title = element_text(color = TEMA$primary)
      )
    
    ggplotly(p) %>%
      layout(
        font = list(family = "Arial", size = 12),
        plot_bgcolor = 'rgba(0,0,0,0)',
        paper_bgcolor = 'rgba(0,0,0,0)'
      )
  })
  
  # Análisis trimestral
  output$grafico_trimestral <- renderPlotly({
    req(datos_filtrados())
    
    if (!all(c("mes", "ano_eje") %in% names(datos_filtrados()))) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "Datos de tiempo no disponibles", 
                 size = 5, color = TEMA$gris) +
        theme_void()
      return(ggplotly(p))
    }
    
    datos_trimestre <- datos_filtrados() %>%
      mutate(
        trimestre = case_when(
          mes %in% 1:3 ~ "Q1",
          mes %in% 4:6 ~ "Q2", 
          mes %in% 7:9 ~ "Q3",
          mes %in% 10:12 ~ "Q4",
          TRUE ~ "Q1"
        )
      ) %>%
      group_by(ano_eje, trimestre) %>%
      summarise(
        total_devengado = sum(devengado, na.rm = TRUE),
        pct_ejecucion = mean(pct_ejecucion, na.rm = TRUE),
        .groups = "drop"
      )
    
    if (nrow(datos_trimestre) == 0) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "No hay datos trimestrales", 
                 size = 5, color = TEMA$gris) +
        theme_void()
      return(ggplotly(p))
    }
    
    p <- ggplot(datos_trimestre, aes(x = trimestre, y = total_devengado/1e6)) +
      geom_col(fill = TEMA$primary, alpha = 0.8) +
      labs(
        title = "Ejecución por Trimestre",
        x = "Trimestre",
        y = "Devengado (Millones S/)"
      ) +
      theme_minimal() +
      theme(
        plot.title = element_text(color = TEMA$primary, size = 14, face = "bold"),
        axis.title = element_text(color = TEMA$dark)
      )
    
    ggplotly(p) %>%
      layout(
        font = list(family = "Arial", size = 12),
        plot_bgcolor = 'rgba(0,0,0,0)',
        paper_bgcolor = 'rgba(0,0,0,0)'
      )
  })
  
  # Comparativo mensual
  output$grafico_comparativo_mensual <- renderPlotly({
    req(datos_filtrados())
    
    if (!all(c("mes", "ano_eje") %in% names(datos_filtrados()))) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "Datos de tiempo no disponibles", 
                 size = 5, color = TEMA$gris) +
        theme_void()
      return(ggplotly(p))
    }
    
    datos_mes <- datos_filtrados() %>%
      group_by(mes) %>%
      summarise(
        devengado_promedio = mean(devengado, na.rm = TRUE),
        pct_ejecucion_promedio = mean(pct_ejecucion, na.rm = TRUE),
        .groups = "drop"
      ) %>%
      mutate(
        mes_nombre = month.name[mes]
      )
    
    if (nrow(datos_mes) == 0) {
      p <- ggplot() +
        annotate("text", x = 0.5, y = 0.5, 
                 label = "No hay datos mensuales", 
                 size = 5, color = TEMA$gris) +
        theme_void()
      return(ggplotly(p))
    }
    
    p <- ggplot(datos_mes, aes(x = reorder(mes_nombre, mes), y = devengado_promedio/1e3)) +
      geom_col(fill = TEMA$secondary, alpha = 0.8) +
      labs(
        title = "Comparativo Mensual - Devengado Promedio",
        x = "Mes",
        y = "Miles de Soles"
      ) +
      theme_minimal() +
      theme(
        plot.title = element_text(color = TEMA$primary, size = 14, face = "bold"),
        axis.title = element_text(color = TEMA$dark),
        axis.text.x = element_text(angle = 45, hjust = 1)
      )
    
    ggplotly(p) %>%
      layout(
        font = list(family = "Arial", size = 12),
        plot_bgcolor = 'rgba(0,0,0,0)',
        paper_bgcolor = 'rgba(0,0,0,0)'
      )
  })
  
  # ==================== OUTPUTS PROGRAMAS PRESUPUESTALES ====================
  
  # Gráfico top programas
  output$grafico_top_programas <- renderPlotly({
    req(datos_filtrados())
    
    datos_programas <- datos_filtrados() %>%
      group_by(desc_programa) %>%
      summarise(
        total_devengado = sum(devengado, na.rm = TRUE),
        total_registros = n(),
        .groups = "drop"
      ) %>%
      arrange(desc(total_devengado)) %>%
      head(10)
    
    p <- ggplot(datos_programas, aes(x = reorder(desc_programa, total_devengado), 
                                     y = total_devengado/1e6)) +
      geom_col(fill = TEMA$primary, alpha = 0.8) +
      coord_flip() +
      labs(x = "Programa Presupuestal", y = "Devengado (Millones S/)", title = "") +
      theme_minimal() +
      theme(
        axis.text = element_text(size = 9),
        axis.text.y = element_text(size = 8)
      )
    
    ggplotly(p, tooltip = c("x", "y"))
  })
  
  # Tabla detalle programas
  output$tabla_detalle_programas <- DT::renderDataTable({
    req(datos_filtrados())
    
    tabla_programas <- datos_filtrados() %>%
      group_by(cod_programa, desc_programa) %>%
      summarise(
        Registros = n(),
        `PIM Total` = sum(pim, na.rm = TRUE),
        `Devengado Total` = sum(devengado, na.rm = TRUE),
        `Girado Total` = sum(girado, na.rm = TRUE),
        `% Ejecución Promedio` = round(mean(pct_ejecucion, na.rm = TRUE), 1),
        .groups = "drop"
      ) %>%
      arrange(desc(`Devengado Total`)) %>%
      select(
        `Código` = cod_programa,
        `Programa` = desc_programa,
        everything()
      )
    
    DT::datatable(tabla_programas, 
                  options = list(pageLength = 10, scrollX = TRUE),
                  rownames = FALSE) %>%
      DT::formatCurrency(c("PIM Total", "Devengado Total", "Girado Total"), 
                         currency = "S/ ", digits = 0)
  })
  
  # Gráfico eficiencia programas
  output$grafico_eficiencia_programas <- renderPlotly({
    req(datos_filtrados())
    
    datos_eficiencia <- datos_filtrados() %>%
      group_by(desc_programa) %>%
      summarise(
        pct_ejecucion = mean(pct_ejecucion, na.rm = TRUE),
        total_devengado = sum(devengado, na.rm = TRUE),
        .groups = "drop"
      ) %>%
      filter(!is.na(pct_ejecucion) & total_devengado > 0) %>%
      arrange(desc(pct_ejecucion)) %>%
      head(15)
    
    p <- plot_ly(datos_eficiencia, 
                 x = ~pct_ejecucion, 
                 y = ~total_devengado/1e6,
                 size = ~total_devengado/1e6,
                 color = ~pct_ejecucion,
                 colors = c("#FF6B6B", "#4ECDC4", "#45B7D1"),
                 text = ~desc_programa,
                 hovertemplate = "<b>%{text}</b><br>% Ejecución: %{x:.1f}%<br>Devengado: S/ %{y:.1f}M<extra></extra>") %>%
      add_markers() %>%
      layout(
        xaxis = list(title = "% Ejecución"),
        yaxis = list(title = "Devengado (Millones S/)"),
        showlegend = FALSE
      )
    
    p
  })
  
  # ==================== OUTPUTS REPORTES DETALLADOS ====================
  
  # Tabla reporte completo
  output$tabla_reporte_completo <- DT::renderDataTable({
    req(datos_filtrados())
    
    tabla_completa <- datos_filtrados() %>%
      select(
        `Departamento` = nombre_dep,
        `Año` = ano_eje,
        `Mes` = mes,
        `Código Programa` = cod_programa,
        `Programa` = desc_programa,
        `PIA` = pia,
        `PIM` = pim,
        `Devengado` = devengado,
        `Girado` = girado,
        `% Ejecución` = pct_ejecucion,
        `Sector` = sector
      ) %>%
      mutate(
        `% Ejecución` = round(`% Ejecución`, 1)
      ) %>%
      arrange(`Departamento`, `Programa`)
    
    DT::datatable(tabla_completa, 
                  options = list(pageLength = 25, scrollX = TRUE, scrollY = "400px"),
                  rownames = FALSE) %>%
      DT::formatCurrency(c("PIA", "PIM", "Devengado", "Girado"), 
                         currency = "S/ ", digits = 0)
  })
  
  # ==================== EVENTOS REACTIVOS ====================
  
  # Aplicar filtros
  observeEvent(input$aplicar_filtros, {
    showNotification("🔄 Aplicando filtros...", type = "message", duration = 1)
  })
  
  # Reset filtros
  observeEvent(input$reset_filtros, {
    updateSelectInput(session, "filtro_departamento", selected = "todos")
    updateSelectInput(session, "filtro_programa", selected = "todos")
    showNotification("🧹 Filtros limpiados", type = "message", duration = 1)
  })
  
  # ==================== HANDLERS DE DESCARGA ====================
  
  # Descargar Excel (formato CSV)
  output$descargar_excel <- downloadHandler(
    filename = function() {
      paste0("reporte_presupuestal_completo_", Sys.Date(), ".csv")
    },
    content = function(file) {
      req(datos_filtrados())
      
      datos_exportar <- datos_filtrados() %>%
        select(
          Departamento = nombre_dep,
          Año = ano_eje,
          Mes = mes,
          Codigo_Programa = cod_programa,
          Programa = desc_programa,
          PIA = pia,
          PIM = pim,
          Devengado = devengado,
          Girado = girado,
          Porcentaje_Ejecucion = pct_ejecucion,
          Sector = sector
        )
      
      write.csv(datos_exportar, file, row.names = FALSE, fileEncoding = "UTF-8")
    },
    contentType = "text/csv"
  )
  
  # Descargar CSV  
  output$descargar_csv <- downloadHandler(
    filename = function() {
      paste0("reporte_presupuestal_resumen_", Sys.Date(), ".csv")
    },
    content = function(file) {
      req(datos_filtrados())
      
      # Crear resumen agregado por departamento para CSV
      datos_exportar <- datos_filtrados() %>%
        group_by(Departamento = nombre_dep) %>%
        summarise(
          Registros = n(),
          PIA_Total = sum(pia, na.rm = TRUE),
          PIM_Total = sum(pim, na.rm = TRUE),
          Devengado_Total = sum(devengado, na.rm = TRUE),
          Girado_Total = sum(girado, na.rm = TRUE),
          Porcentaje_Ejecucion_Promedio = round(mean(pct_ejecucion, na.rm = TRUE), 2),
          Programas_Distintos = n_distinct(cod_programa),
          .groups = "drop"
        ) %>%
        arrange(desc(Devengado_Total))
      
      write.csv(datos_exportar, file, row.names = FALSE, fileEncoding = "UTF-8")
    },
    contentType = "text/csv"
  )
  
  # ==================== EVENTOS DE BOTONES ====================
  
  # Generar reporte
  observeEvent(input$generar_reporte, {
    req(datos_filtrados())
    
    showNotification("📊 Generando reporte estadístico...", type = "message", duration = 3)
    
    # Simular procesamiento
    Sys.sleep(1)
    
    total_registros <- nrow(datos_filtrados())
    total_devengado <- sum(datos_filtrados()$devengado, na.rm = TRUE)
    pct_promedio <- mean(datos_filtrados()$pct_ejecucion, na.rm = TRUE)
    departamentos <- n_distinct(datos_filtrados()$nombre_dep)
    programas <- n_distinct(datos_filtrados()$cod_programa)
    
    mensaje_reporte <- paste0(
      "📊 REPORTE ESTADÍSTICO GENERADO\n",
      "═══════════════════════════════\n",
      "📋 Registros totales: ", scales::comma(total_registros), "\n",
      "💰 Total devengado: S/ ", scales::comma(total_devengado/1e6, accuracy = 0.1), "M\n",
      "📈 % Ejecución promedio: ", round(pct_promedio, 1), "%\n",
      "🌍 Departamentos: ", departamentos, "\n",
      "🎯 Programas: ", programas
    )
    
    showModal(modalDialog(
      title = "📊 Reporte Estadístico",
      pre(mensaje_reporte),
      easyClose = TRUE,
      footer = tagList(
        modalButton("Cerrar")
      )
    ))
  })
  
  # Actualizar datos
  observeEvent(input$actualizar_datos, {
    showNotification("🔄 Actualizando datos...", type = "message", duration = 2)
    
    # Simular actualización
    Sys.sleep(0.5)
    
    # Forzar recalculo de datos reactivos
    datos_completos <- inicializar_datos_completos()
    datos_globales$demo <- datos_completos$datos_demo
    datos_globales$geo <- datos_completos$sistema_geo
    
    showNotification("✅ Datos actualizados correctamente", type = "success", duration = 3)
  })
}

# ============================================================================
# EJECUCIÓN DE LA APLICACIÓN
# ============================================================================

# Ejecutar la aplicación Shiny
shinyApp(ui = ui, server = server)

