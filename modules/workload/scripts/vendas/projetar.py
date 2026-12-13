"""Projeto Glue: vendas.

Script isolado deste projeto. Suporte e evolucao: so esta pasta
(modules/workload/scripts/vendas/). Nao altere o script de comercial.

Biblioteca extra (so este job): simplejson — python_modules em datamesh-glue-jobs.tf.
Nao usa unidecode (essa lib e so do projeto comercial).

Entrada simulada: exemplo_pedidos -> exemplo_pedidos_projecao.
Args: GLUE_PROJECT, DATABASE, SOURCE_TABLE, TARGET_TABLE, TARGET_PATH, COLUMNS.
"""
import sys
import simplejson as json
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.context import SparkContext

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

print(json.dumps({
    "glue_project": args["GLUE_PROJECT"],
    "linhas": df.count(),
}))

df.write.mode("overwrite").parquet(args["TARGET_PATH"])

job.commit()
