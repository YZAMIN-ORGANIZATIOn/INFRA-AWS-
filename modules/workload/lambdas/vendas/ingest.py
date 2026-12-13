"""Projeto Lambda: vendas — ingestao CSV para o bronze.

Pasta isolada: modules/workload/lambdas/vendas/. Nao altere comercial.
Copia origin/vendas/origin.csv -> bronze/<tabela>/ingest.csv
"""
import os
import boto3

s3 = boto3.client("s3")


def handler(event, context):
    bucket = os.environ["LAKE_BUCKET"]
    origin_key = os.environ["ORIGIN_CSV_KEY"]
    dest_key = os.environ["BRONZE_CSV_KEY"]
    s3.copy_object(
        Bucket=bucket,
        CopySource={"Bucket": bucket, "Key": origin_key},
        Key=dest_key,
    )
    return {
        "ok": True,
        "project": os.environ["LAMBDA_PROJECT"],
        "step": "ingest",
        "origin": f"s3://{bucket}/{origin_key}",
        "bronze": f"s3://{bucket}/{dest_key}",
    }
