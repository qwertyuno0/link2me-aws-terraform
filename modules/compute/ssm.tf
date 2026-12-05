resource "aws_ssm_parameter" "image_tag" {
  name  = "${var.ssm_prefix}/IMAGE_TAG"
  type  = "String"
  value = var.image_tag

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "migrate_tag" {
  name  = "${var.ssm_prefix}/MIGRATE_TAG"
  type  = "String"
  value = var.migrate_image_tag

  lifecycle {
    ignore_changes = [value]
  }
}
