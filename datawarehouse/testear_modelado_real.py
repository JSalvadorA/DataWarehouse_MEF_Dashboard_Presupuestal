#!/usr/bin/env python3
"""
TESTEOS REALES DEL MODELADO - Data Warehouse Validación
=======================================================
Valida si el modelado implementado funciona correctamente en la práctica,
no solo en teoría.
"""

import sqlite3
import pandas as pd
from datetime import datetime
import warnings
warnings.filterwarnings('ignore')

class TestearModeladoReal:
    """Testea el modelado del DW con casos reales"""
    
    def __init__(self, db_path: str = "presupuesto_dw_vectorizado.db"):
        self.db_path = db_path
        self.conn = None
        self.resultados = {}
        
    def conectar(self):
        """Conectar a la base de datos"""
        try:
            self.conn = sqlite3.connect(self.db_path)
            print(f"✅ Conectado a: {self.db_path}")
            return True
        except Exception as e:
            print(f"❌ Error conectando: {e}")
            return False
    
    def test_1_integridad_basica(self):
        """TEST 1: Verificar integridad básica de datos"""
        print("\n" + "="*60)
        print("🧪 TEST 1: INTEGRIDAD BÁSICA DE DATOS")
        print("="*60)
        
        resultados = {}
        
        # 1.1 Verificar que todas las tablas existen y tienen datos
        tablas_esperadas = [
            'DimTiempo', 'DimGobierno', 'DimPrograma', 
            'DimFuncional', 'DimGeografia', 'DimClasificadorGasto', 
            'FactEjecucion'
        ]
        
        print("\n📊 Conteo de registros por tabla:")
        for tabla in tablas_esperadas:
            try:
                cursor = self.conn.execute(f"SELECT COUNT(*) FROM {tabla}")
                count = cursor.fetchone()[0]
                resultados[f'count_{tabla.lower()}'] = count
                status = "✅" if count > 0 else "❌"
                print(f"   {status} {tabla}: {count:,} registros")
            except Exception as e:
                print(f"   ❌ {tabla}: ERROR - {e}")
                resultados[f'count_{tabla.lower()}'] = 0
        
        # 1.2 Verificar integridad referencial básica
        print("\n🔗 Verificando integridad referencial:")
        
        queries_integridad = [
            ("Hechos sin dimensión tiempo", """
                SELECT COUNT(*) FROM FactEjecucion f 
                LEFT JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo 
                WHERE t.id_tiempo IS NULL
            """),
            ("Hechos sin dimensión gobierno", """
                SELECT COUNT(*) FROM FactEjecucion f 
                LEFT JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno 
                WHERE g.id_gobierno IS NULL
            """),
            ("Hechos sin dimensión programa", """
                SELECT COUNT(*) FROM FactEjecucion f 
                LEFT JOIN DimPrograma p ON f.id_programa = p.id_programa 
                WHERE p.id_programa IS NULL
            """),
            ("Hechos con valores nulos críticos", """
                SELECT COUNT(*) FROM FactEjecucion 
                WHERE id_tiempo IS NULL OR id_gobierno IS NULL 
                   OR id_programa IS NULL OR id_funcional IS NULL
            """)
        ]
        
        for descripcion, query in queries_integridad:
            try:
                cursor = self.conn.execute(query)
                count = cursor.fetchone()[0]
                status = "✅" if count == 0 else "❌"
                print(f"   {status} {descripcion}: {count:,}")
                resultados[f'integridad_{descripcion.lower().replace(" ", "_")}'] = count
            except Exception as e:
                print(f"   ❌ {descripcion}: ERROR - {e}")
        
        # 1.3 Verificar totales financieros
        print("\n💰 Verificando totales financieros:")
        try:
            cursor = self.conn.execute("""
                SELECT 
                    COUNT(*) as registros,
                    SUM(devengado) as total_devengado,
                    SUM(girado) as total_girado,
                    AVG(devengado) as promedio_devengado,
                    MAX(devengado) as max_devengado
                FROM FactEjecucion
            """)
            
            row = cursor.fetchone()
            registros, total_dev, total_gir, prom_dev, max_dev = row
            
            print(f"   📊 Registros: {registros:,}")
            print(f"   💵 Total devengado: ${total_dev:,.2f}")
            print(f"   💵 Total girado: ${total_gir:,.2f}")
            print(f"   📈 Promedio devengado: ${prom_dev:,.2f}")
            print(f"   🔝 Máximo devengado: ${max_dev:,.2f}")
            
            # Verificar que los totales son razonables
            if total_dev > 1000000:  # Al menos 1M
                print("   ✅ Totales financieros parecen razonables")
            else:
                print("   ⚠️ Totales financieros parecen bajos")
            
            resultados['total_devengado'] = float(total_dev) if total_dev else 0
            resultados['total_girado'] = float(total_gir) if total_gir else 0
            
        except Exception as e:
            print(f"   ❌ Error verificando totales: {e}")
        
        self.resultados['test_1'] = resultados
        return resultados
    
    def test_2_performance_consultas(self):
        """TEST 2: Performance de consultas típicas"""
        print("\n" + "="*60)  
        print("🧪 TEST 2: PERFORMANCE DE CONSULTAS TÍPICAS")
        print("="*60)
        
        consultas_tipicas = [
            ("Agregación por región", """
                SELECT 
                    g.desc_sector,
                    COUNT(*) as registros,
                    SUM(f.devengado) as total_devengado
                FROM FactEjecucion f
                JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno
                GROUP BY g.desc_sector
                ORDER BY total_devengado DESC
                LIMIT 10
            """),
            
            ("Top 10 programas por monto", """
                SELECT 
                    p.cod_programa,
                    p.desc_programa,
                    SUM(f.devengado) as total_devengado
                FROM FactEjecucion f
                JOIN DimPrograma p ON f.id_programa = p.id_programa
                GROUP BY p.cod_programa, p.desc_programa
                ORDER BY total_devengado DESC
                LIMIT 10
            """),
            
            ("Ejecución mensual 2023", """
                SELECT 
                    t.mes,
                    t.descripcion_mes,
                    COUNT(*) as registros,
                    SUM(f.devengado) as devengado_mes
                FROM FactEjecucion f
                JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
                WHERE t.ano_eje = 2023
                GROUP BY t.mes, t.descripcion_mes
                ORDER BY t.mes
            """),
            
            ("Join completo (todas dimensiones)", """
                SELECT 
                    g.desc_sector,
                    p.desc_programa,
                    fn.desc_funcion,
                    ge.nombre_dep,
                    SUM(f.devengado) as total
                FROM FactEjecucion f
                JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno
                JOIN DimPrograma p ON f.id_programa = p.id_programa  
                JOIN DimFuncional fn ON f.id_funcional = fn.id_funcional
                JOIN DimGeografia ge ON f.id_geo = ge.id_geo
                LIMIT 100
            """)
        ]
        
        resultados = {}
        
        for nombre, query in consultas_tipicas:
            print(f"\n🔍 Ejecutando: {nombre}")
            try:
                inicio = datetime.now()
                
                df = pd.read_sql_query(query, self.conn)
                
                duracion = (datetime.now() - inicio).total_seconds()
                
                print(f"   ⏱️ Tiempo: {duracion:.2f}s")
                print(f"   📊 Resultados: {len(df):,} filas")
                
                # Mostrar muestra de resultados
                if len(df) > 0:
                    print(f"   🔍 Muestra (primeras 3 filas):")
                    for i, row in df.head(3).iterrows():
                        valores = " | ".join([str(v)[:30] for v in row.values])
                        print(f"      {i+1}: {valores}")
                
                status = "✅" if duracion < 10.0 else "⚠️"  # Menos de 10s es bueno
                print(f"   {status} Performance: {'BUENA' if duracion < 10.0 else 'LENTA'}")
                
                resultados[nombre.lower().replace(" ", "_")] = {
                    'duracion_segundos': duracion,
                    'filas_resultado': len(df),
                    'performance': 'BUENA' if duracion < 10.0 else 'LENTA'
                }
                
            except Exception as e:
                print(f"   ❌ ERROR: {e}")
                resultados[nombre.lower().replace(" ", "_")] = {
                    'error': str(e)
                }
        
        self.resultados['test_2'] = resultados
        return resultados
        
    def test_3_calidad_dimensional(self):
        """TEST 3: Validar calidad dimensional real"""
        print("\n" + "="*60)
        print("🧪 TEST 3: CALIDAD DIMENSIONAL REAL")
        print("="*60)
        
        resultados = {}
        
        # 3.1 Analizar separación código/descripción
        print("\n🔧 Validando separación código/descripción:")
        
        validaciones_sep = [
            ("DimGobierno - códigos/descripciones", """
                SELECT 
                    COUNT(*) as total,
                    COUNT(CASE WHEN cod_sector = '' OR cod_sector IS NULL THEN 1 END) as cod_sector_vacios,
                    COUNT(CASE WHEN desc_sector = '' OR desc_sector IS NULL THEN 1 END) as desc_sector_vacios,
                    COUNT(CASE WHEN cod_pliego = '' OR cod_pliego IS NULL THEN 1 END) as cod_pliego_vacios,
                    COUNT(CASE WHEN desc_pliego = '' OR desc_pliego IS NULL THEN 1 END) as desc_pliego_vacios
                FROM DimGobierno
            """),
            
            ("Valores anómalos en clasificador", """
                SELECT 
                    COUNT(*) as total,
                    COUNT(CASE WHEN clase_gto = '. 0' THEN 1 END) as clase_gto_anomalo,
                    COUNT(CASE WHEN grupo_bs = 'nan' THEN 1 END) as grupo_bs_nan,
                    COUNT(CASE WHEN ind_ahorro = 'nan' THEN 1 END) as ind_ahorro_nan
                FROM DimClasificadorGasto
            """)
        ]
        
        for descripcion, query in validaciones_sep:
            try:
                cursor = self.conn.execute(query)
                resultado = cursor.fetchone()
                print(f"   📊 {descripcion}:")
                if isinstance(resultado, tuple):
                    columnas = [col[0] for col in cursor.description]
                    for col, val in zip(columnas, resultado):
                        print(f"      {col}: {val:,}")
                        
            except Exception as e:
                print(f"   ❌ {descripcion}: ERROR - {e}")
        
        # 3.2 Verificar duplicados potenciales
        print("\n🔍 Verificando duplicados semánticos:")
        
        queries_duplicados = [
            ("Gobiernos con mismo código pero desc diferente", """
                SELECT cod_sector, COUNT(DISTINCT desc_sector) as desc_diferentes
                FROM DimGobierno 
                GROUP BY cod_sector
                HAVING COUNT(DISTINCT desc_sector) > 1
                LIMIT 5
            """),
            
            ("Programas similares (muestra)", """
                SELECT cod_programa, desc_programa
                FROM DimPrograma
                WHERE desc_programa LIKE '%SALUD%'
                LIMIT 5
            """)
        ]
        
        for descripcion, query in queries_duplicados:
            try:
                df = pd.read_sql_query(query, self.conn)
                print(f"   🔍 {descripcion}: {len(df):,} casos")
                if len(df) > 0:
                    for i, row in df.head(3).iterrows():
                        print(f"      Ejemplo: {dict(row)}")
                        
            except Exception as e:
                print(f"   ❌ {descripcion}: ERROR - {e}")
        
        # 3.3 Rangos de códigos por dimensión  
        print("\n📏 Rangos de códigos por dimensión:")
        
        queries_rangos = [
            ("Sectores", "SELECT MIN(cod_sector) as min_cod, MAX(cod_sector) as max_cod, COUNT(*) as total FROM DimGobierno"),
            ("Programas", "SELECT MIN(cod_programa) as min_cod, MAX(cod_programa) as max_cod, COUNT(*) as total FROM DimPrograma"),
            ("Departamentos", "SELECT MIN(cod_dep) as min_cod, MAX(cod_dep) as max_cod, COUNT(*) as total FROM DimGeografia")
        ]
        
        for nombre, query in queries_rangos:
            try:
                cursor = self.conn.execute(query)
                min_cod, max_cod, total = cursor.fetchone()
                print(f"   📊 {nombre}: Rango {min_cod}-{max_cod}, Total: {total:,}")
                
            except Exception as e:
                print(f"   ❌ {nombre}: ERROR - {e}")
        
        self.resultados['test_3'] = resultados
        return resultados
    
    def test_4_casos_edge_limites(self):
        """TEST 4: Casos Edge y Límites"""
        print("\n" + "="*60)
        print("🧪 TEST 4: CASOS EDGE Y LÍMITES")
        print("="*60)
        
        resultados = {}
        
        # 4.1 Consultas con filtros complejos
        print("\n🔍 Consultas con filtros complejos:")
        
        consultas_complejas = [
            ("Filtro por múltiples dimensiones", """
                SELECT 
                    COUNT(*) as registros,
                    SUM(devengado) as total_devengado
                FROM FactEjecucion f
                JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
                JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno
                JOIN DimPrograma p ON f.id_programa = p.id_programa
                WHERE t.ano_eje = 2023
                  AND g.desc_sector LIKE '%REGIONAL%'
                  AND p.cod_programa BETWEEN '0001' AND '0100'
                  AND f.devengado > 1000000
            """),
            
            ("Búsqueda por código vs descripción", """
                SELECT 
                    'POR_CODIGO' as tipo_busqueda,
                    COUNT(*) as registros,
                    AVG(f.devengado) as promedio_devengado
                FROM FactEjecucion f
                JOIN DimPrograma p ON f.id_programa = p.id_programa
                WHERE p.cod_programa = '0090'
                
                UNION ALL
                
                SELECT 
                    'POR_DESCRIPCION' as tipo_busqueda,
                    COUNT(*) as registros,
                    AVG(f.devengado) as promedio_devengado
                FROM FactEjecucion f
                JOIN DimPrograma p ON f.id_programa = p.id_programa
                WHERE p.desc_programa LIKE '%LOGROS DE APRENDIZAJE%'
            """),
            
            ("Agregación masiva con múltiples GROUP BY", """
                SELECT 
                    g.desc_sector,
                    t.mes,
                    COUNT(*) as registros,
                    SUM(f.devengado) as total_dev,
                    MIN(f.devengado) as min_dev,
                    MAX(f.devengado) as max_dev,
                    ROUND(AVG(f.devengado), 2) as prom_dev
                FROM FactEjecucion f
                JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno  
                JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
                WHERE f.devengado > 0
                GROUP BY g.desc_sector, t.mes
                HAVING COUNT(*) > 1000
                ORDER BY total_dev DESC
                LIMIT 20
            """)
        ]
        
        for nombre, query in consultas_complejas:
            print(f"\n   🔍 {nombre}:")
            try:
                inicio = datetime.now()
                df = pd.read_sql_query(query, self.conn)
                duracion = (datetime.now() - inicio).total_seconds()
                
                print(f"      ⏱️ Tiempo: {duracion:.2f}s")
                print(f"      📊 Resultados: {len(df):,} filas")
                
                if len(df) > 0:
                    for i, row in df.head(2).iterrows():
                        valores = " | ".join([str(v)[:25] for v in row.values])
                        print(f"         {i+1}: {valores}")
                
                status = "✅" if duracion < 15.0 else "⚠️"
                print(f"      {status} Performance: {'BUENA' if duracion < 15.0 else 'LENTA'}")
                
                resultados[nombre.lower().replace(" ", "_")] = {
                    'duracion_segundos': duracion,
                    'filas_resultado': len(df)
                }
                
            except Exception as e:
                print(f"      ❌ ERROR: {e}")
        
        # 4.2 Casos extremos de valores
        print(f"\n🔍 Casos extremos de valores:")
        
        casos_extremos = [
            ("Registros con devengado = 0", "SELECT COUNT(*) FROM FactEjecucion WHERE devengado = 0"),
            ("Registros con devengado máximo", "SELECT COUNT(*) FROM FactEjecucion WHERE devengado = (SELECT MAX(devengado) FROM FactEjecucion)"),
            ("Registros con girado > devengado", "SELECT COUNT(*) FROM FactEjecucion WHERE girado > devengado"),
            ("Programas con un solo registro", """
                SELECT COUNT(*) FROM (
                    SELECT id_programa FROM FactEjecucion 
                    GROUP BY id_programa 
                    HAVING COUNT(*) = 1
                )
            """)
        ]
        
        for descripcion, query in casos_extremos:
            try:
                cursor = self.conn.execute(query)
                count = cursor.fetchone()[0]
                print(f"   📊 {descripcion}: {count:,}")
                resultados[descripcion.lower().replace(" ", "_")] = count
            except Exception as e:
                print(f"   ❌ {descripcion}: ERROR - {e}")
        
        self.resultados['test_4'] = resultados
        return resultados
    
    def test_5_usabilidad_reportes(self):
        """TEST 5: Usabilidad para Reportes"""
        print("\n" + "="*60)
        print("🧪 TEST 5: USABILIDAD PARA REPORTES")
        print("="*60)
        
        resultados = {}
        
        # 5.1 Reporte típico de presupuesto
        print("\n📊 Reporte típico de presupuesto (por región/año):")
        
        query_reporte = """
        SELECT 
            CASE 
                WHEN g.desc_sector LIKE '%REGIONAL%' THEN g.desc_sector
                WHEN g.desc_sector LIKE '%LIMA%' THEN 'LIMA METROPOLITANA'
                ELSE 'OTROS_GOBIERNOS'
            END as region_tipo,
            t.ano_eje,
            COUNT(*) as total_registros,
            ROUND(SUM(f.devengado), 2) as total_devengado_soles,
            ROUND(SUM(f.girado), 2) as total_girado_soles,
            ROUND((SUM(f.girado) / SUM(f.devengado)) * 100, 1) as porcentaje_ejecucion
        FROM FactEjecucion f
        JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno
        JOIN DimTiempo t ON f.id_tiempo = t.id_tiempo
        WHERE f.devengado > 0
        GROUP BY region_tipo, t.ano_eje
        ORDER BY region_tipo, t.ano_eje
        """
        
        try:
            inicio = datetime.now()
            df_reporte = pd.read_sql_query(query_reporte, self.conn)
            duracion = (datetime.now() - inicio).total_seconds()
            
            print(f"   ⏱️ Tiempo generación: {duracion:.2f}s")
            print(f"   📊 Filas del reporte: {len(df_reporte):,}")
            
            if len(df_reporte) > 0:
                print(f"   📋 Vista previa del reporte:")
                for i, row in df_reporte.head(5).iterrows():
                    region = row['region_tipo'][:20]
                    ano = row['ano_eje']
                    devengado = f"{row['total_devengado_soles']:,.0f}"
                    ejecucion = f"{row['porcentaje_ejecucion']:.1f}%"
                    print(f"      {region} {ano}: S/{devengado} ({ejecucion})")
            
            resultados['reporte_presupuesto'] = {
                'duracion_segundos': duracion,
                'filas_generadas': len(df_reporte),
                'usable': 'SI' if duracion < 5.0 and len(df_reporte) > 0 else 'NO'
            }
            
        except Exception as e:
            print(f"   ❌ ERROR generando reporte: {e}")
        
        # 5.2 Dashboard básico por región/tiempo
        print(f"\n📊 Dashboard básico (top programas por región):")
        
        query_dashboard = """
        SELECT 
            g.desc_sector as region,
            p.desc_programa as programa,
            COUNT(*) as num_registros,
            ROUND(SUM(f.devengado), 2) as total_devengado,
            ROUND(AVG(f.devengado), 2) as promedio_devengado
        FROM FactEjecucion f
        JOIN DimGobierno g ON f.id_gobierno = g.id_gobierno
        JOIN DimPrograma p ON f.id_programa = p.id_programa
        WHERE g.desc_sector IN (
            SELECT desc_sector FROM DimGobierno 
            GROUP BY desc_sector 
            ORDER BY COUNT(*) DESC 
            LIMIT 3
        )
        GROUP BY g.desc_sector, p.desc_programa
        HAVING SUM(f.devengado) > 1000000000
        ORDER BY g.desc_sector, total_devengado DESC
        """
        
        try:
            inicio = datetime.now()
            df_dashboard = pd.read_sql_query(query_dashboard, self.conn)
            duracion = (datetime.now() - inicio).total_seconds()
            
            print(f"   ⏱️ Tiempo generación: {duracion:.2f}s")
            print(f"   📊 Programas destacados: {len(df_dashboard):,}")
            
            if len(df_dashboard) > 0:
                print(f"   🏆 Top programas por región:")
                region_actual = ""
                for i, row in df_dashboard.head(6).iterrows():
                    if row['region'] != region_actual:
                        region_actual = row['region']
                        print(f"      📍 {region_actual[:25]}:")
                    
                    programa = row['programa'][:35]
                    monto = f"{row['total_devengado']:,.0f}"
                    print(f"         • {programa}: S/{monto}")
            
            resultados['dashboard_basico'] = {
                'duracion_segundos': duracion,
                'programas_destacados': len(df_dashboard),
                'usable': 'SI' if duracion < 8.0 and len(df_dashboard) > 0 else 'NO'
            }
            
        except Exception as e:
            print(f"   ❌ ERROR generando dashboard: {e}")
        
        # 5.3 Validación de "se ve bien" para usuario final
        print(f"\n👁️ Validación visual para usuario final:")
        
        validaciones_visuales = [
            ("Montos sin decimales raros", """
                SELECT COUNT(*) FROM FactEjecucion 
                WHERE devengado != ROUND(devengado, 2)
            """),
            ("Descripciones legibles (no códigos)", """
                SELECT COUNT(*) as total,
                COUNT(CASE WHEN desc_programa LIKE '%[0-9][0-9][0-9][0-9]%' THEN 1 END) as con_numeros
                FROM DimPrograma
            """),
            ("Fechas coherentes", """
                SELECT 
                    MIN(ano_eje) as ano_min,
                    MAX(ano_eje) as ano_max,
                    COUNT(DISTINCT ano_eje) as anos_distintos
                FROM DimTiempo
            """)
        ]
        
        for descripcion, query in validaciones_visuales:
            try:
                cursor = self.conn.execute(query)
                resultado = cursor.fetchone()
                
                if descripcion == "Montos sin decimales raros":
                    count = resultado[0]
                    print(f"   {'✅' if count == 0 else '⚠️'} {descripcion}: {count:,}")
                elif descripcion == "Descripciones legibles (no códigos)":
                    total, con_numeros = resultado
                    pct = (con_numeros / total) * 100 if total > 0 else 0
                    print(f"   {'⚠️' if pct > 50 else '✅'} {descripcion}: {pct:.1f}% tienen números")
                elif descripcion == "Fechas coherentes":
                    ano_min, ano_max, anos_distintos = resultado
                    print(f"   ✅ {descripcion}: {ano_min}-{ano_max} ({anos_distintos} años)")
                
            except Exception as e:
                print(f"   ❌ {descripcion}: ERROR - {e}")
        
        self.resultados['test_5'] = resultados
        return resultados
    
    def ejecutar_todos_los_tests(self):
        """Ejecutar todos los tests del modelado"""
        print("🚀 INICIANDO TESTEOS REALES DEL MODELADO")
        print("="*80)
        
        if not self.conectar():
            return False
        
        # Test 1: Integridad básica
        test1 = self.test_1_integridad_basica()
        
        # Test 2: Performance
        test2 = self.test_2_performance_consultas()
        
        # Test 3: Calidad dimensional
        test3 = self.test_3_calidad_dimensional()
        
        # Test 4: Casos edge y límites
        test4 = self.test_4_casos_edge_limites()
        
        # Test 5: Usabilidad para reportes
        test5 = self.test_5_usabilidad_reportes()
        
        # Resumen final
        self.mostrar_resumen_final()
        
        return True
    
    def mostrar_resumen_final(self):
        """Mostrar resumen de todos los tests"""
        print("\n" + "="*80)
        print("📋 RESUMEN FINAL DE TESTEOS")
        print("="*80)
        
        print("\n🎯 CONCLUSIONES:")
        
        # Conclusiones basadas en resultados
        total_hechos = self.resultados.get('test_1', {}).get('count_factejecucion', 0)
        total_devengado = self.resultados.get('test_1', {}).get('total_devengado', 0)
        
        if total_hechos > 3000000 and total_devengado > 1000000000:
            print("   ✅ MODELADO EXITOSO: Datos cargados correctamente")
        else:
            print("   ⚠️ MODELADO INCOMPLETO: Revisar carga de datos")
            
        print(f"\n📊 MÉTRICAS CLAVE:")
        print(f"   • Hechos procesados: {total_hechos:,}")
        print(f"   • Total devengado: ${total_devengado:,.2f}")
        
        print(f"\n💡 RECOMENDACIONES:")
        print("   • Ejecutar queries adicionales según necesidades de negocio")
        print("   • Validar reportes finales con usuarios")
        print("   • Monitorear performance en consultas complejas")

def main():
    """Función principal"""
    tester = TestearModeladoReal()
    tester.ejecutar_todos_los_tests()

if __name__ == "__main__":
    main()