terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

provider "aws" {
  region = "ap-south-1"

  default_tags {
    tags = {
      Project     = "link2me"
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

module "network" {
  source              = "../../modules/network"
  name                = "link2me-dev"
  azs                 = ["ap-south-1a", "ap-south-1b"]
  public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]
}

#compute module 

module "compute" {
  source            = "../../modules/compute"
  name              = "link2me-dev"
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  alb_sg_id         = module.network.alb_sg_id
  app_sg_id         = module.network.app_sg_id
}
