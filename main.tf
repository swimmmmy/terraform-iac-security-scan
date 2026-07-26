provider "aws" {
  region = "ap-northeast-2"
}

# ------------------------------------------------------------
# 0) S3 로그 버킷 암호화용 KMS 키
# ------------------------------------------------------------
resource "aws_kms_key" "logs" {
  description         = "고객 관리 키 - 로그 버킷 암호화용"
  enable_key_rotation = true
}

# ------------------------------------------------------------
# 1) 로그 저장용 S3 버킷
# ------------------------------------------------------------
resource "aws_s3_bucket" "logs" {
  bucket = "company-web-logs-2026"
}

resource "aws_s3_bucket_acl" "logs_acl" {
  bucket = aws_s3_bucket.logs.id
  acl    = "private"
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.logs.arn
    }
  }
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id
  versioning_configuration {
    status = "Enabled"
  }
}

# ------------------------------------------------------------
# 2) 웹 + DB 보안 그룹 (내부망만 허용)
# ------------------------------------------------------------
resource "aws_security_group" "web" {
  name = "web-sg"

  ingress {
    description = "SSH from internal VPN only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"] # 회사 내부망(VPC)만 허용
  }

  ingress {
    description = "MySQL from internal network only"
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"] # 내부 서버 대역만 허용
  }

  egress {
    description = "Outbound restricted to internal network"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["10.0.0.0/16"] # 전체 인터넷(0.0.0.0/0) -> 내부망으로 축소
  }
}

# ------------------------------------------------------------
# 3) 사용자 DB
# ------------------------------------------------------------
resource "aws_db_instance" "users" {
  identifier          = "company-users"
  engine              = "mysql"
  instance_class      = "db.t3.micro"
  allocated_storage   = 20
  username            = "admin"
  password            = var.db_password
  skip_final_snapshot = true

  publicly_accessible     = false
  storage_encrypted       = true
  backup_retention_period = 7
  deletion_protection     = true
}

# ------------------------------------------------------------
# 4) 첨부파일용 EBS 볼륨
# ------------------------------------------------------------
resource "aws_ebs_volume" "attachments" {
  availability_zone = "ap-northeast-2a"
  size              = 20
  encrypted         = true
  kms_key_id        = aws_kms_key.logs.arn
}
