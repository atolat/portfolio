# Remote state, shared by Arpan's Mac and Sensei (Spark). Never delete this file:
# without it Terraform starts from empty local state and tries to recreate the site.
terraform {
  backend "s3" {
    bucket         = "cachemeifyoucan-tfstate"
    key            = "portfolio/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "cachemeifyoucan-tflock"
    encrypt        = true
  }
}
