# Bucket de state do workload, DENTRO de cada conta-membro.
resource "aws_s3_bucket" "tfstate_management" {
  bucket = "sss-datamesh-tfstate-management-709587652649"
}

resource "aws_s3_bucket_versioning" "tfstate_management" {
  bucket = aws_s3_bucket.tfstate_management.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate_management" {
  bucket = aws_s3_bucket.tfstate_management.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate_management" {
  bucket                  = aws_s3_bucket.tfstate_management.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "tfstate_dev" {
  provider = aws.dev
  bucket   = "sss-datamesh-tfstate-${aws_organizations_account.this["dev"].id}"
}

resource "aws_s3_bucket_versioning" "tfstate_dev" {
  provider = aws.dev
  bucket   = aws_s3_bucket.tfstate_dev.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate_dev" {
  provider = aws.dev
  bucket   = aws_s3_bucket.tfstate_dev.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate_dev" {
  provider                = aws.dev
  bucket                  = aws_s3_bucket.tfstate_dev.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "tfstate_hom" {
  provider = aws.hom
  bucket   = "sss-datamesh-tfstate-${aws_organizations_account.this["hom"].id}"
}

resource "aws_s3_bucket_versioning" "tfstate_hom" {
  provider = aws.hom
  bucket   = aws_s3_bucket.tfstate_hom.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate_hom" {
  provider = aws.hom
  bucket   = aws_s3_bucket.tfstate_hom.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate_hom" {
  provider                = aws.hom
  bucket                  = aws_s3_bucket.tfstate_hom.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "tfstate_prod" {
  provider = aws.prod
  bucket   = "sss-datamesh-tfstate-${aws_organizations_account.this["prod"].id}"
}

resource "aws_s3_bucket_versioning" "tfstate_prod" {
  provider = aws.prod
  bucket   = aws_s3_bucket.tfstate_prod.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate_prod" {
  provider = aws.prod
  bucket   = aws_s3_bucket.tfstate_prod.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate_prod" {
  provider                = aws.prod
  bucket                  = aws_s3_bucket.tfstate_prod.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
