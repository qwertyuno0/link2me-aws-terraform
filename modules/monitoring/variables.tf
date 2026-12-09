variable "name" {
  type = string
}

variable "alert_email" {
  type = string
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "asg_name" {
  type = string
}

variable "db_instance_id" {
  type = string
}

variable "redis_cluster_id" {
  type = string
}

variable "cpu_threshold" {
  type    = number
  default = 80
}

variable "alb_5xx_threshold" {
  type    = number
  default = 10
}

variable "db_free_storage_bytes" {
  type    = number
  default = 2147483648
}

variable "eval_periods" {
  type    = number
  default = 3
}
