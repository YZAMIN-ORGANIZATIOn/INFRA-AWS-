"""Projeto Glue: comercial.

Script isolado deste projeto. Suporte e evolucao: so esta pasta
(modules/workload/scripts/comercial/). Nao altere o script de vendas.

Biblioteca extra (so este job): unidecode — python_modules em datamesh-glue-jobs.tf.

Entrada simulada: exemplo_clientes -> exemplo_clientes_projecao.
Args: GLUE_PROJECT, DATABASE, SOURCE_TABLE, TARGET_TABLE, TARGET_PATH, COLUMNS.
"""
import sys
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.context import SparkContext
from pyspark.sql.functions import col, udf
from pyspark.sql.types import StringType
from unidecode import unidecode

args = getResolvedOptions(sys.argv, [
    "JOB_NAME",
    "GLUE_PROJECT",
    "DATABASE",
    "SOURCE_TABLE",
    "TARGET_TABLE",
    "TARGET_PATH",
    "COLUMNS",
])

sc = SparkContext()
glue_ctx = GlueContext(sc)
spark = glue_ctx.spark_session
job = Job(glue_ctx)
job.init(args["JOB_NAME"], args)

cols = [c.strip() for c in args["COLUMNS"].split(",") if c.strip()]

source = glue_ctx.create_dynamic_frame.from_catalog(
    database=args["DATABASE"],
    table_name=args["SOURCE_TABLE"],
)
df = source.select_fields(cols).toDF()

if "nome" in df.columns:
    sem_acento = udf(lambda v: unidecode(v) if v is not None else None, StringType())
    df = df.withColumn("nome", sem_acento(col("nome")))

df.write.mode("overwrite").parquet(args["TARGET_PATH"])

job.commit()
