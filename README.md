# DevSecOps(Infrastructure) 과제 - 취약한 인프라 코드 스캔 및 수정


## 1. Overview

`lab/homework/vulnerable/main.tf`를 tfsec으로 스캔하여 위험한 설정을 찾아내고,
수정 후 재스캔하여 **CRITICAL·HIGH를 0으로 만드는 것**이 목표였습니다.

- 스캔 도구: [tfsec](https://github.com/aquasecurity/tfsec) (Docker 기반 실행)
- 대상 파일: `homework/vulnerable/main.tf` → `homework/fixed/main.tf`

## 2. 스캔 결과 요약

| 구분 | CRITICAL | HIGH | MEDIUM | LOW | 총 문제 수 |
|---|---|---|---|---|---|
| **고치기 전** (vulnerable) | 4 | 10 | 5 | 5 | 24 |
| **고친 후** (fixed) | **0** | **0** | 2 | 2 | 4 |

전/후 스캔 결과 캡처: [`scan-results-before-after.png`](./scan-results-before-after.png)

과제 기준(CRITICAL·HIGH를 0으로 만들기)을 충족했습니다. 남은 MEDIUM/LOW 4건은
백업 보관 기간, IAM 인증, 보안그룹 설명, 성능 인사이트 등 추가 권장 하드닝 항목으로,
과제 안내에 따라 남아 있어도 무방한 항목입니다.

## 3. 수정 이유 (항목별)

| # | 문제 | 원본 코드 | 수정 내용 | 이유 |
|---|---|---|---|---|
| 1 | SG SSH(22) 인그레스 전체 공개 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]` (내부망만 허용) | 전 세계에서 SSH 무차별 로그인 시도가 가능한 상태였음 |
| 2 | SG MySQL(3306) 인그레스 전체 공개 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]` (내부망만 허용) | DB 포트가 인터넷에 노출되어 있었음 |
| 3 | SG 이그레스 전체 공개 | `cidr_blocks = ["0.0.0.0/0"]` | `["10.0.0.0/16"]` (내부망으로 축소) | 내부 데이터가 임의의 외부 목적지로 유출될 수 있었음 |
| 4 | RDS 퍼블릭 접근 허용 | `publicly_accessible = true` | `publicly_accessible = false` | 데이터베이스가 인터넷에서 직접 접근 가능한 상태였음 |
| 5 | RDS 비밀번호 하드코딩 | `password = "admin1234!"` | `password = var.db_password` | 코드(git 히스토리)에 비밀번호가 평문으로 영구 노출됨 |
| 6 | RDS 스토리지 미암호화 | `storage_encrypted` 없음 | `storage_encrypted = true` | 탈취 시 데이터가 평문으로 노출될 수 있었음 |
| 7 | EBS 볼륨 미암호화 | `encrypted` 없음 | `encrypted = true` + `kms_key_id` 지정 | 디스크 탈취 시 데이터 보호 불가 |
| 8 | S3 버킷 ACL 공개 | `acl = "public-read"` | `acl = "private"` | 로그 파일을 누구나 다운로드 가능했음 |
| 9 | S3 퍼블릭 액세스 차단 없음 | 관련 리소스 없음 | `aws_s3_bucket_public_access_block` 추가 (4개 옵션 모두 true) | PUT으로 공개 ACL/정책이 적용될 여지를 원천 차단 |
| 10 | S3 버킷 미암호화 | 암호화 설정 없음 | `aws_s3_bucket_server_side_encryption_configuration` + KMS 키 추가 | 저장된 로그 데이터 암호화 |
| 11 | S3 버저닝 미설정 | 없음 | `aws_s3_bucket_versioning` 추가 (Enabled) | 삭제/변조 시 복구 가능하도록 함 |

## 4. 한 줄 회고

가장 위험하다고 느낀 항목은 RDS의 `publicly_accessible = true`였습니다.
데이터베이스가 인터넷에 그대로 노출되어 있으면 보안그룹 설정 실수 하나만 겹쳐도
전체 고객 데이터가 유출될 수 있다는 것을 실습을 통해 체감했습니다.

## 5. 파일 구성

```
.
├── README.md                          # 이 파일
├── scan-results-before-after.png      # 스캔 결과 캡처 (고치기 전/후)
└── homework/
    └── fixed/
        ├── main.tf                    # 수정한 Terraform 코드
        └── variables.tf               # db_password 변수 선언
```
