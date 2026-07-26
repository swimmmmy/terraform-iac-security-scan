variable "db_password" {
  description = "RDS 관리자 비밀번호 (실제 값은 코드에 넣지 않고 TF_VAR_db_password 환경변수나 시크릿 매니저로 주입)"
  type        = string
  sensitive   = true
}
