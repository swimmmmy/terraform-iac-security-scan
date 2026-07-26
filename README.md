

Readme · MD
# DevSecOps(Infrastructure) 과제 - 취약한 인프라 코드 스캔 및 수정
 
WHS4 · DevSecOps(Infrastructure) · 멘토 김동현
 
## 1. 과제 개요
 
이번 과제에서는 tfsec을 이용해 `lab/homework/vulnerable/main.tf`에 있는 Terraform 코드의
취약한 설정을 찾아 수정한 뒤 다시 스캔해서 CRITICAL과 HIGH 항목이 모두 없어지는지 확인했다.
 
- 스캔 도구: [tfsec](https://github.com/aquasecurity/tfsec) (Docker로 실행)
- 대상 파일: `homework/vulnerable/main.tf` → `homework/fixed/main.tf`
## 2. 스캔 결과 요약
 
| 구분 | CRITICAL | HIGH | MEDIUM | LOW | 총 문제 수 |
|---|---|---|---|---|---|
| 고치기 전 (vulnerable) | 4 | 10 | 5 | 5 | 24 |
| 고친 후 (fixed) | 0 | 0 | 2 | 2 | 4 |
 
수정 후 다시 스캔해 보니 CRITICAL과 HIGH가 모두 0으로 나왔고, 과제에서 요구한 조건을
만족했다. 남은 MEDIUM과 LOW 항목(백업 보관 기간, IAM 인증, 보안그룹 설명, 성능 인사이트)은
과제 기준에서는 수정하지 않아도 되는 항목들이었고, 바로 위험한 설정은 아니어서 그대로 두었다.
 
전/후 스캔 결과 캡처:
 
![스캔 결과 - 고치기 전/후](./scan-results-before-after.png)
 
## 3. 수정 이유
 
| # | 문제 | 원래 코드 | 어떻게 고쳤나 | 왜 고쳤나 |
|---|---|---|---|---|
| 1 | SSH(22) 포트를 아무나 접속 가능하게 열어둠 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]`로 내부망만 허용 | 외부에서 누구나 SSH 접속을 시도할 수 있어 위험했다 |
| 2 | MySQL(3306) 포트도 전체 공개 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]`로 내부망만 허용 | DB 포트가 인터넷에 그대로 열려 있는 상태였다 |
| 3 | 나가는 트래픽(egress)도 전체 허용 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]`로 축소 | 내부 데이터가 아무 외부 주소로나 나갈 수 있는 상태였다 |
| 4 | RDS를 외부에서 바로 접근 가능하게 설정 | `publicly_accessible = true` | `false`로 변경 | 데이터베이스가 인터넷에 직접 노출돼 있었다 |
| 5 | 비밀번호를 코드에 그대로 적어둠 | `password = "admin1234!"` | `password = var.db_password` | 비밀번호를 코드에 직접 적어두면 Git에 그대로 남기 때문에 변수로 바꿨다 |
| 6 | RDS 스토리지 암호화 안 함 | `storage_encrypted` 없음 | `storage_encrypted = true` 추가 | 저장된 데이터를 보호하기 위해 암호화를 적용했다 |
| 7 | EBS 볼륨 암호화 안 함 | `encrypted` 없음 | `encrypted = true` + KMS 키 지정 | 디스크가 유출돼도 내용을 못 읽게 하기 위해 |
| 8 | S3 버킷을 공개(public-read)로 설정 | `acl = "public-read"` | `acl = "private"` | 로그 파일을 아무나 다운로드할 수 있는 상태였다 |
| 9 | S3에 퍼블릭 액세스 차단 설정이 없음 | 관련 리소스 없음 | `aws_s3_bucket_public_access_block` 추가 | 나중에라도 실수로 공개 ACL/정책이 걸리는 걸 막기 위해 |
| 10 | S3 버킷 암호화 안 함 | 암호화 설정 없음 | 서버 측 암호화(KMS) 설정 추가 | 저장된 로그 데이터도 암호화하기 위해 |
| 11 | S3 버저닝 설정 안 함 | 없음 | 버저닝 활성화 | 로그가 실수로 삭제되거나 변경돼도 복구할 수 있게 하기 위해 |
 
## 4. 회고
 
가장 위험하다고 느낀 것은 RDS를 외부에서 바로 접근할 수 있도록 설정한 부분이었다.
이번 과제를 하면서 데이터베이스는 작은 설정 하나만 잘못돼도 큰 보안 문제로 이어질 수
있다는 점을 알게 되었고, 기본 보안 설정의 중요성을 다시 느꼈다.
 
## 5. 고친 main.tf 전체 코드
 
```hcl
provider "aws" {
  region = "ap-northeast-2"
}
 
# 0) S3 로그 버킷 암호화용 KMS 키
resource "aws_kms_key" "logs" {
  description         = "고객 관리 키 - 로그 버킷 암호화용"
  enable_key_rotation = true
}
 
# 1) 로그 저장용 S3 버킷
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
 
# 2) 웹 + DB 보안 그룹 (내부망만 허용)
resource "aws_security_group" "web" {
  name = "web-sg"
 
  ingress {
    description = "SSH from internal VPN only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"] # 내부 네트워크만 허용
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
 
# 3) 사용자 DB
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
 
# 4) 첨부파일용 EBS 볼륨
resource "aws_ebs_volume" "attachments" {
  availability_zone = "ap-northeast-2a"
  size              = 20
  encrypted         = true
  kms_key_id        = aws_kms_key.logs.arn
}
```
 
### variables.tf
 
```hcl
variable "db_password" {
  description = "RDS 관리자 비밀번호 (실제 값은 코드에 넣지 않고 TF_VAR_db_password 환경변수나 시크릿 매니저로 주입)"
  type        = string
  sensitive   = true
}
```
 
## 6. 파일 구성
 
```
.
├── README.md                          # 이 파일
├── scan-results-before-after.png      # 스캔 결과 캡처 (고치기 전/후)
└── homework/
    └── fixed/
        ├── main.tf                    # 수정한 Terraform 코드
        └── variables.tf               # db_password 변수 선언
```
 
