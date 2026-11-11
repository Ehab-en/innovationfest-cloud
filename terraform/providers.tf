# Single provider, pinned to the project's assigned Region (eu-north-1).
# Every resource is tagged Project=innovationfest via default_tags.
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = var.project
    }
  }
}
