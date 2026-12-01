data "aws_region" "current" {}

data "aws_ecr_repository" "app" {
  name = "link2me"
}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}
