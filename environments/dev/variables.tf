variable "alert_email" {
  type = string
}

variable "cpu_threshold" {
  type    = number
  default = 50
}

variable "alb_5xx_threshold" {
  type    = number
  default = 5
}

variable "db_free_storage_bytes" {
  type    = number
  default = 2147483648
}

variable "eval_periods" {
  type    = number
  default = 2
}
