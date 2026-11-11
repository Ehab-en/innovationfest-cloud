data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# First az_count Availability Zones in the Region.
data "aws_availability_zones" "available" {
  state = "available"
}

# Latest Amazon Linux 2023 x86_64 AMI via the public SSM parameter.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  name = var.project

  azs = slice(data.aws_availability_zones.available.names, 0, var.az_count)

  # /24 subnets carved from the VPC CIDR.
  public_subnet_cidrs  = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnet_cidrs = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, i + 10)]
}
