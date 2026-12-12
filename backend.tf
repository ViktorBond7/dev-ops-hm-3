
terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
    # backend "s3" {
    #   bucket         = "terraform-state-bucket-viktor-001001" # Назва S3-бакета
    #   key            = "lesson-5/terraform.tfstate"           # Шлях до файлу стейту
    #   region         = "us-west-2"                            # Регіон AWS
    #   dynamodb_table = "terraform-locks"                      # Назва таблиці DynamoDB
    #   encrypt        = true                                   # Шифрування файлу стейту
    # }
}


