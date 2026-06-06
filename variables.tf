variable "region" {
  description = "AWS region for resource deployment"
  type        = string
  default     = "us-east-1"
}

variable "localstack_endpoint" {
  description = "Endpoint URL for LocalStack"
  type        = string
  default     = "http://localhost:4566"
}

variable "project_name" {
  description = "Name of the project, used as a prefix for resource naming"
  type        = string
  default     = "fintech"
}
