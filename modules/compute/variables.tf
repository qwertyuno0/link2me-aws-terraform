variable "name" {
  type = string
}
variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "alb_sg_id" {
  type = string
}

variable "app_sg_id" {
  type = string
}

variable "image_tag" {
  type    = string
  default = "v1"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}
variable "instance_count" {
  type    = number
  default = 3
}

variable "app_port" {
  type    = number
  default = 3000
}


variable "ssm_parameter_arns" {
  type = list(string)
}

variable "ssm_prefix" {
  type    = string
  default = "/link2me/dev"
}

variable "migrate_image_tag" {
  type    = string
  default = "migrate"
}
