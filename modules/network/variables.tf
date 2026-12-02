variable "name" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "azs" {
  type = list(string)
}

variable "public_subnet_cidrs" {
  type = list(string)
}

variable "app_port" {
  type    = number
  default = 3000
}

variable "private_subnet_cidrs" {
  type    = list(string)
  default = []
}
