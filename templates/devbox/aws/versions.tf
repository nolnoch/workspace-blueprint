terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0" # tested with 6.75.0; roots pin the current release (see examples/)
    }
  }
}
