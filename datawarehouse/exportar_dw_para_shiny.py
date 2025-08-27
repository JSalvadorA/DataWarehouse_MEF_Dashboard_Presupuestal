#!/usr/bin/env python3
"""
EXPORTADOR DE DATAWAREHOUSE PARA R/SHINY
==========================================
Exporta todas las tablas del DW a archivos CSV optimizados para R/Shiny
"""

import pandas as pd
import sqlite3
import os
from datetime import datetime
from pathlib import Path

class ExportadorDWParaShiny:
    def __init__(self, db_path="presupuesto_dw_vectorizado.db", output_dir="data_shiny"):
        self.db_path = db_path
        self.output_dir = output_dir
        self.conn = None
        
        # Crear directorio de salida
        Path(self.output_dir).mkdir(exist_ok=True)
        
        # Estadísticas de exportación
        self.stats = {
            'inicio': datetime.now(),
            'tablas_exportadas': {},
            'total_registros': 0,
            'archivos_generados': []
        }
    
    def conectar(self):
        """Conectar a la base de datos"""
        try:
            self.conn = sqlite3.connect(self.db_path)
            print(f"✅ Conectado a: {self.db_path}")
            return True
        except Exception as e:
            print(f"❌ Error conectando: {e}")
            return False
    
    def exportar_dimension(self, tabla, nombre_archivo=None):
        """Exportar una tabla dimensión a CSV"""
        if nombre_archivo is None:
            nombre_archivo = f"{tabla.lower()}.csv"
            
        archivo_salida = os.path.join(self.output_dir, nombre_archivo)
        
        try:
            print(f"📤 Exportando {tabla}...")
            
            # Leer tabla completa
            df = pd.read_sql_query(f"SELECT * FROM {tabla}", self.conn)
            
            # Limpiar datos para R
            df = self.limpiar_para_r(df)
            
            # Exportar a CSV
            df.to_csv(archivo_salida, index=False, encoding='utf-8')
            
            self.stats['tablas_exportadas'][tabla] = len(df)
            self.stats['total_registros'] += len(df)
            self.stats['archivos_generados'].append(archivo_salida)
            
            print(f"   ✅ {len(df):,} registros → {nombre_archivo}")
            
        except Exception as e:
            print(f"   ❌ Error exportando {tabla}: {e}")
    
    def exportar_hechos_optimizado(self):
        """Exportar tabla de hechos con optimizaciones para Shiny"""
        print(f"📤 Exportando FactEjecucion (tabla grande)...")
        
        try:
            # Query con JOINs para tener datos listos para Shiny
            query_hechos = """
            SELECT 
                f.id_hecho,
                t.ano_eje,
                t.mes,
                t.descripcion_mes,
                t.trimestre,
                t.semestre,
                geo.cod_dep,
                geo.nombre_dep,
                geo.cod_prov,
                geo.nombre_prov,
                geo.cod_dist,
                geo.nombre_dist,
                gov.cod_sector,
                gov.desc_sector,
                gov.cod_pliego,
                gov.desc_pliego,
                gov.cod_ejecutora,
                gov.desc_ejecutora,
                p.cod_programa,
                p.desc_programa,
                p.tipo_prod_proy,
                fn.cod_funcion,
                fn.desc_funcion,
                fn.cod_grupo_funcional,
                fn.desc_grupo_funcional,
                cl.cod_fuente,
                cl.desc_fuente,
                cl.cod_categoria,
                cl.desc_categoria,
                cl.cod_generica,
                cl.desc_generica,
                f.pia,
                f.pim,
                f.certificado,
                f.compromiso_anual,
                f.devengado,
                f.girado,
                f.fuente_datos
            FROM FactEjecucion f
            LEFT JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
            LEFT JOIN DimGobierno gov ON f.id_gobierno = gov.id_gobierno
            LEFT JOIN DimGeografia geo ON f.id_geo = geo.id_geo
            LEFT JOIN DimPrograma p ON f.id_programa = p.id_programa
            LEFT JOIN DimFuncional fn ON f.id_funcional = fn.id_funcional
            LEFT JOIN DimClasificadorGasto cl ON f.id_clasificador = cl.id_clasificador
            """
            
            # Exportar por chunks para manejar memoria
            chunk_size = 100000
            archivo_hechos = os.path.join(self.output_dir, "fact_ejecucion_completo.csv")
            
            print(f"   📊 Procesando en chunks de {chunk_size:,} registros...")
            
            # Obtener total de registros
            total_query = "SELECT COUNT(*) FROM FactEjecucion"
            total_registros = pd.read_sql_query(total_query, self.conn).iloc[0, 0]
            
            print(f"   📈 Total a procesar: {total_registros:,} registros")
            
            # Procesar por chunks
            first_chunk = True
            registros_procesados = 0
            
            for offset in range(0, total_registros, chunk_size):
                chunk_query = f"{query_hechos} LIMIT {chunk_size} OFFSET {offset}"
                df_chunk = pd.read_sql_query(chunk_query, self.conn)
                
                # Limpiar datos para R
                df_chunk = self.limpiar_para_r(df_chunk)
                
                # Escribir chunk (header solo en el primer chunk)
                mode = 'w' if first_chunk else 'a'
                header = first_chunk
                
                df_chunk.to_csv(archivo_hechos, mode=mode, header=header, index=False, encoding='utf-8')
                
                registros_procesados += len(df_chunk)
                progreso = (registros_procesados / total_registros) * 100
                
                print(f"   📊 Progreso: {registros_procesados:,}/{total_registros:,} ({progreso:.1f}%)")
                
                first_chunk = False
            
            self.stats['tablas_exportadas']['FactEjecucion'] = total_registros
            self.stats['total_registros'] += total_registros
            self.stats['archivos_generados'].append(archivo_hechos)
            
            print(f"   ✅ FactEjecucion completa exportada: {total_registros:,} registros")
            
        except Exception as e:
            print(f"   ❌ Error exportando FactEjecucion: {e}")
    
    def crear_tabla_resumen_ejecutivo(self):
        """Crear tabla resumen para KPIs del dashboard"""
        print(f"📤 Creando tabla resumen ejecutivo...")
        
        try:
            query_resumen = """
            SELECT 
                t.ano_eje,
                t.mes,
                geo.nombre_dep as departamento,
                gov.desc_sector as sector,
                gov.cod_pliego,
                gov.desc_pliego,
                gov.cod_ejecutora,
                gov.desc_ejecutora,
                p.cod_programa,
                p.desc_programa,
                fn.desc_funcion as funcion,
                COUNT(*) as num_registros,
                SUM(f.pia) as total_pia,
                SUM(f.pim) as total_pim,
                SUM(f.devengado) as total_devengado,
                SUM(f.girado) as total_girado,
                ROUND(CASE WHEN SUM(f.devengado) > 0 THEN (SUM(f.girado) / SUM(f.devengado)) * 100 ELSE 0 END, 2) as pct_ejecucion
            FROM FactEjecucion f
            LEFT JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
            LEFT JOIN DimGobierno gov ON f.id_gobierno = gov.id_gobierno
            LEFT JOIN DimGeografia geo ON f.id_geo = geo.id_geo
            LEFT JOIN DimPrograma p ON f.id_programa = p.id_programa
            LEFT JOIN DimFuncional fn ON f.id_funcional = fn.id_funcional
            WHERE f.devengado > 0
            GROUP BY t.ano_eje, t.mes, geo.nombre_dep, gov.desc_sector, gov.cod_pliego, gov.desc_pliego, gov.cod_ejecutora, gov.desc_ejecutora, p.cod_programa, p.desc_programa, fn.desc_funcion
            ORDER BY total_devengado DESC
            """
            
            df_resumen = pd.read_sql_query(query_resumen, self.conn)
            df_resumen = self.limpiar_para_r(df_resumen)
            
            archivo_resumen = os.path.join(self.output_dir, "resumen_ejecutivo.csv")
            df_resumen.to_csv(archivo_resumen, index=False, encoding='utf-8')
            
            self.stats['tablas_exportadas']['ResumenEjecutivo'] = len(df_resumen)
            self.stats['total_registros'] += len(df_resumen)
            self.stats['archivos_generados'].append(archivo_resumen)
            
            print(f"   ✅ Resumen ejecutivo: {len(df_resumen):,} registros")
            
        except Exception as e:
            print(f"   ❌ Error creando resumen: {e}")
    
    def crear_catalogo_geografico(self):
        """Crear catálogo geográfico simplificado para filtros"""
        print(f"📤 Creando catálogo geográfico...")
        
        try:
            query_geo = """
            SELECT DISTINCT
                cod_dep,
                nombre_dep as departamento,
                cod_prov,
                nombre_prov as provincia,
                COUNT(*) as num_distritos
            FROM DimGeografia
            GROUP BY cod_dep, nombre_dep, cod_prov, nombre_prov
            ORDER BY nombre_dep, nombre_prov
            """
            
            df_geo = pd.read_sql_query(query_geo, self.conn)
            df_geo = self.limpiar_para_r(df_geo)
            
            archivo_geo = os.path.join(self.output_dir, "catalogo_geografico.csv")
            df_geo.to_csv(archivo_geo, index=False, encoding='utf-8')
            
            self.stats['archivos_generados'].append(archivo_geo)
            print(f"   ✅ Catálogo geográfico: {len(df_geo):,} registros")
            
        except Exception as e:
            print(f"   ❌ Error creando catálogo geográfico: {e}")
    
    def limpiar_para_r(self, df):
        """Limpiar DataFrame para compatibilidad con R"""
        # Reemplazar NaN con NA (R)
        df = df.fillna('NA')
        
        # Limpiar nombres de columnas (R no gusta espacios/caracteres especiales)
        df.columns = df.columns.str.replace(' ', '_')
        df.columns = df.columns.str.replace('(', '')
        df.columns = df.columns.str.replace(')', '')
        df.columns = df.columns.str.replace('/', '_')
        
        # Convertir fechas a formato ISO
        for col in df.columns:
            if df[col].dtype == 'object' and 'fecha' in col.lower():
                try:
                    df[col] = pd.to_datetime(df[col]).dt.strftime('%Y-%m-%d')
                except:
                    pass  # Si no se puede convertir, mantener original
        
        return df
    
    def crear_metadata_r(self):
        """Crear archivo de metadatos para R"""
        metadata = {
            'exportacion': {
                'fecha': datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
                'fuente': self.db_path,
                'total_registros': self.stats['total_registros'],
                'tablas_exportadas': len(self.stats['tablas_exportadas'])
            },
            'archivos': self.stats['archivos_generados'],
            'tablas': self.stats['tablas_exportadas']
        }
        
        # Guardar como R script
        r_metadata = os.path.join(self.output_dir, "metadata.R")
        with open(r_metadata, 'w', encoding='utf-8') as f:
            f.write("# METADATA DE EXPORTACIÓN DATAWAREHOUSE\n")
            f.write(f"# Generado: {metadata['exportacion']['fecha']}\n\n")
            f.write("metadata <- list(\n")
            f.write(f"  fecha_exportacion = '{metadata['exportacion']['fecha']}',\n")
            f.write(f"  fuente_db = '{metadata['exportacion']['fuente']}',\n")
            f.write(f"  total_registros = {metadata['exportacion']['total_registros']},\n")
            f.write("  archivos = c(\n")
            for archivo in metadata['archivos']:
                f.write(f"    '{os.path.basename(archivo)}',\n")
            f.write("  ),\n")
            f.write("  tablas = list(\n")
            for tabla, count in metadata['tablas'].items():
                f.write(f"    {tabla} = {count},\n")
            f.write("  )\n)\n")
        
        print(f"✅ Metadata R creado: {r_metadata}")
    
    def exportar_todo(self):
        """Exportar todas las tablas necesarias para Shiny"""
        print("🚀 INICIANDO EXPORTACIÓN PARA R/SHINY")
        print("=" * 60)
        
        if not self.conectar():
            return False
        
        try:
            # 1. Exportar dimensiones
            print(f"\n📋 EXPORTANDO DIMENSIONES...")
            self.exportar_dimension("DimTiempo", "dim_tiempo.csv")
            self.exportar_dimension("DimGobierno", "dim_gobierno.csv") 
            self.exportar_dimension("DimPrograma", "dim_programa.csv")
            self.exportar_dimension("DimFuncional", "dim_funcional.csv")
            self.exportar_dimension("DimGeografia", "dim_geografia.csv")
            self.exportar_dimension("DimClasificadorGasto", "dim_clasificador.csv")
            
            # 2. Exportar hechos optimizado
            print(f"\n📊 EXPORTANDO TABLA DE HECHOS...")
            self.exportar_hechos_optimizado()
            
            # 3. Crear tablas auxiliares
            print(f"\n🔧 CREANDO TABLAS AUXILIARES...")
            self.crear_tabla_resumen_ejecutivo()
            self.crear_catalogo_geografico()
            
            # 4. Crear metadata
            self.crear_metadata_r()
            
            # Mostrar estadísticas finales
            self.mostrar_estadisticas_finales()
            
            return True
            
        except Exception as e:
            print(f"❌ Error en exportación: {e}")
            return False
        finally:
            if self.conn:
                self.conn.close()
    
    def mostrar_estadisticas_finales(self):
        """Mostrar estadísticas de la exportación"""
        fin = datetime.now()
        duracion = fin - self.stats['inicio']
        
        print(f"\n" + "="*60)
        print("🎉 EXPORTACIÓN COMPLETADA")
        print("="*60)
        print(f"⏱️ Tiempo total: {duracion}")
        print(f"📊 Total registros exportados: {self.stats['total_registros']:,}")
        print(f"📁 Archivos generados: {len(self.stats['archivos_generados'])}")
        print(f"📂 Directorio de salida: {self.output_dir}")
        
        print(f"\n📋 Tablas exportadas:")
        for tabla, count in self.stats['tablas_exportadas'].items():
            print(f"   • {tabla}: {count:,} registros")
        
        print(f"\n📁 Archivos generados:")
        for archivo in self.stats['archivos_generados']:
            size_mb = os.path.getsize(archivo) / 1024 / 1024
            print(f"   • {os.path.basename(archivo)}: {size_mb:.1f} MB")
        
        print(f"\n✅ DATOS LISTOS PARA R/SHINY EN: {self.output_dir}/")

def main():
    """Función principal"""
    exportador = ExportadorDWParaShiny(
        db_path="presupuesto_dw_vectorizado.db",
        output_dir="data_shiny"
    )
    
    exito = exportador.exportar_todo()
    
    if exito:
        print(f"\n🎯 SIGUIENTE PASO: Ejecutar R/Shiny con los archivos en 'data_shiny/'")
    else:
        print(f"\n❌ EXPORTACIÓN FALLIDA")

if __name__ == "__main__":
    main()