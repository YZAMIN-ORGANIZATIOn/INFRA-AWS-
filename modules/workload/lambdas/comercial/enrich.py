"""Projeto Lambda: comercial — enriquece Athena com Excel.

Le a tabela Athena de clientes, junta lookup.xlsx (segmento) e grava
exemplo_clientes_enriquecido (CSV no silver, consultavel no Athena).
"""
import csv
import io
import os
import time
import boto3
from xlsxutil import read_xlsx_rows

athena = boto3.client("athena")
s3 = boto3.client("s3")


def _query_athena(database, workgroup, sql, output_s3):
    started = athena.start_query_execution(
        QueryString=sql,
        QueryExecutionContext={"Database": database},
        WorkGroup=workgroup,
        ResultConfiguration={"OutputLocation": output_s3},
    )
    qid = started["QueryExecutionId"]
    for _ in range(40):
        st = athena.get_query_execution(QueryExecutionId=qid)
        state = st["QueryExecution"]["Status"]["State"]
        if state in ("SUCCEEDED", "FAILED", "CANCELLED"):
            break
        time.sleep(1)
    if state != "SUCCEEDED":
        reason = st["QueryExecution"]["Status"].get("StateChangeReason", state)
        raise RuntimeError(f"Athena {state}: {reason}")
    result = athena.get_query_results(QueryExecutionId=qid)
    rows_n = result["ResultSet"]["Rows"]
    if len(rows_n) < 2:
        return []
    headers = [c.get("VarCharValue", "") for c in rows_n[0]["Data"]]
    out = []
    for row in rows_n[1:]:
        vals = [c.get("VarCharValue", "") for c in row["Data"]]
        out.append(dict(zip(headers, vals)))
    return out


def _read_bronze_csv(bucket, prefix):
    listed = s3.list_objects_v2(Bucket=bucket, Prefix=prefix)
    rows = []
    for obj in listed.get("Contents", []):
        key = obj["Key"]
        if not key.endswith(".csv"):
            continue
        body = s3.get_object(Bucket=bucket, Key=key)["Body"].read().decode("utf-8")
        reader = csv.DictReader(io.StringIO(body))
        rows.extend(list(reader))
    return rows


def handler(event, context):
    bucket = os.environ["LAKE_BUCKET"]
    database = os.environ["ATHENA_DATABASE"]
    workgroup = os.environ["ATHENA_WORKGROUP"]
    source_table = os.environ["SOURCE_TABLE"]
    target_key = os.environ["ENRICH_CSV_KEY"]
    excel_key = os.environ["LOOKUP_XLSX_KEY"]
    join_on = os.environ.get("LOOKUP_KEY", "id")
    athena_out = os.environ["ATHENA_OUTPUT"]
    bronze_prefix = os.environ["BRONZE_PREFIX"]

    xlsx = s3.get_object(Bucket=bucket, Key=excel_key)["Body"].read()
    lookup_rows = read_xlsx_rows(xlsx)
    lookup = {str(r.get(join_on, "")).strip(): r for r in lookup_rows if r.get(join_on)}

    try:
        base = _query_athena(
            database,
            workgroup,
            f'SELECT * FROM "{database}"."{source_table}"',
            athena_out,
        )
        source = "athena"
    except Exception:
        base = _read_bronze_csv(bucket, bronze_prefix)
        source = "s3-bronze"

    extra_cols = []
    if lookup_rows:
        extra_cols = [c for c in lookup_rows[0].keys() if c != join_on]

    enriched = []
    for row in base:
        key = str(row.get(join_on, "")).strip()
        extra = lookup.get(key, {})
        merged = dict(row)
        for col in extra_cols:
            merged[col] = extra.get(col, "")
        enriched.append(merged)

    fieldnames = list(base[0].keys()) if base else [join_on]
    for col in extra_cols:
        if col not in fieldnames:
            fieldnames.append(col)

    buf = io.StringIO()
    writer = csv.DictWriter(buf, fieldnames=fieldnames, extrasaction="ignore")
    writer.writeheader()
    writer.writerows(enriched)

    s3.put_object(
        Bucket=bucket,
        Key=target_key,
        Body=buf.getvalue().encode("utf-8"),
        ContentType="text/csv",
    )
    return {
        "ok": True,
        "project": os.environ["LAMBDA_PROJECT"],
        "step": "enrich",
        "source": source,
        "rows": len(enriched),
        "target": f"s3://{bucket}/{target_key}",
    }
