variable "project" {
  description = "Project/name prefix and Project tag value."
  type        = string
  default     = "innovationfest"
}

variable "region" {
  description = "AWS Region. Fixed to the project's assigned Region; do not change."
  type        = string
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to span."
  type        = number
  default     = 2
}

variable "instance_type" {
  description = "EC2 instance type for the app tier."
  type        = string
  default     = "t3.micro"
}

variable "asg_min" {
  type    = number
  default = 2
}

variable "asg_desired" {
  type    = number
  default = 2
}

variable "asg_max" {
  type    = number
  default = 4
}

variable "budget_limit_usd" {
  description = "Monthly cost budget in USD."
  type        = string
  default     = "10"
}

variable "budget_email" {
  description = "Email address to receive budget alerts."
  type        = string
  default     = "ehabalmusallmi02@gmail.com"
}

variable "app_port" {
  description = "Port the Flask app listens on behind the ALB."
  type        = number
  default     = 8080
}
