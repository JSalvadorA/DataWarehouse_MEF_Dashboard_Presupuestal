# 📊 Data Warehouse y Dashboard Presupuestal SUNASS

Sistema integrado de análisis presupuestal que incluye un ETL vectorizado para procesar datos y un dashboard interactivo en R Shiny para visualización.

## 🏗️ Estructura del Proyecto

```
├── datawarehouse/          # ETL y procesamiento de datos
│   ├── etl_vectorizado.py          # Script principal ETL
│   ├── testear_modelado_real.py    # Testing del DW
│   └── exportar_dw_para_shiny.py   # Exportar datos para dashboard
├── dashboard/              # Aplicación Shiny
│   ├── appv0.R                     # App principal
│   ├── data_processing.R           # Procesamiento de datos
│   ├── geo_utils.R                 # Utilidades geoespaciales
│   └── data_shiny/                 # Datos del dashboard
├── requirements.txt        # Dependencias Python
└── README.md              # Este archivo
```

## 🚀 Reproducibilidad

### 1. Data Warehouse (ETL)
```bash
# Instalar dependencias Python
pip install -r requirements.txt

# Ejecutar ETL completo
python datawarehouse/etl_vectorizado.py

# Exportar datos para dashboard
python datawarehouse/exportar_dw_para_shiny.py

# Verificar calidad de datos
python datawarehouse/testear_modelado_real.py
```

### 2. Dashboard Shiny
```r
# Instalar dependencias R
install.packages(c("shiny", "shinydashboard", "DT", "plotly", 
                   "leaflet", "dplyr", "ggplot2"))

# Ejecutar dashboard
shiny::runApp('dashboard/')
```

## 📋 Archivos Principales

### Data Warehouse
- `etl_vectorizado.py`: ETL híbrido optimizado con despivotado vectorizado
- `testear_modelado_real.py`: Tests de integridad y performance del DW
- `exportar_dw_para_shiny.py`: Exportación de datos para el dashboard

### Dashboard  
- `appv0.R`: Dashboard interactivo con mapas y visualizaciones
- `data_processing.R`: Módulo de procesamiento de datos
- `geo_utils.R`: Sistema geoespacial para mapas

## 💾 Datos

Los datos se procesan desde archivos Excel y se almacenan en:
- Base SQLite: `presupuesto_dw_vectorizado.db`
- CSVs exportados: `data_shiny/`

*Nota: Los archivos de datos originales no se incluyen en el repositorio por ser muy grandes*