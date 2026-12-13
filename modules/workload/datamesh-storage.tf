resource "aws_s3_bucket" "datamesh" {
  bucket = local.lake_bucket
  tags   = merge(local.common_tags, { Name = "${local.datamesh_name}-lake", Layer = "datamesh" })
}

resource "aws_s3_bucket_versioning" "datamesh" {
  bucket = aws_s3_bucket.datamesh.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "datamesh" {
  bucket = aws_s3_bucket.datamesh.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "datamesh" {
  bucket                  = aws_s3_bucket.datamesh.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "layer" {
  for_each = toset(local.layers)
  bucket   = aws_s3_bucket.datamesh.id
  key      = "${each.key}/"
}

resource "aws_s3_bucket" "athena_results" {
  bucket = local.athena_bucket
  tags   = merge(local.common_tags, { Name = "${local.datamesh_name}-athena-results" })
}

resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id
  rule {
    id     = "expire-query-results"
    status = "Enabled"
    filter { prefix = "results/" }
    expiration { days = 30 }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "athena_results" {
  bucket                  = aws_s3_bucket.athena_results.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
