terraform {
  backend "s3" {
    # Will use workspace-specific state files
    bucket         = "dr-terraform-state-primary-12345"
    key            = "multi-region-dr/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-state-lock-dr"
    encrypt        = true
  }
}