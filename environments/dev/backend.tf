terraform {
  backend "s3" {
    bucket       = "link2me-tfstate-rajvardhan"
    key          = "dev/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
