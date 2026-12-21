variable "project_name" {
  description = "Short name used as a prefix for resource names. Lowercase letters, numbers and hyphens only."
  type        = string
  default     = "eks-platform"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.project_name))
    error_message = "project_name must be 3-24 characters: lowercase letters, numbers or hyphens."
  }
}

variable "environment" {
  description = "Environment name, for example dev, staging or prod."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-1"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version, for example 1.31. Null lets EKS pick its current default; pin this before running a shared environment so upgrades are a deliberate change."
  type        = string
  default     = null

  validation {
    condition     = var.kubernetes_version == null || can(regex("^[0-9]+\\.[0-9]+$", var.kubernetes_version))
    error_message = "kubernetes_version must look like 1.31, or be null."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the platform VPC. Subnets are carved out of this as /24s, so a /16 leaves room to grow."
  type        = string
  default     = "10.30.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR block, for example 10.30.0.0/16."
  }
}

variable "az_count" {
  description = "Number of availability zones to spread subnets and nodes across."
  type        = number
  default     = 3

  validation {
    condition     = contains([2, 3], var.az_count)
    error_message = "az_count must be 2 or 3. EKS needs at least two; three is the usual default."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway for all private subnets instead of one per AZ. Cheaper, and fine for dev; set false for prod so an AZ failure does not take egress with it."
  type        = bool
  default     = true
}

variable "node_instance_types" {
  description = "Instance types for the managed node group. More than one type gives the autoscaler somewhere to go when one type is short on capacity."
  type        = list(string)
  default     = ["m6i.large", "m5.large"]

  validation {
    condition     = length(var.node_instance_types) > 0
    error_message = "node_instance_types must contain at least one instance type."
  }
}

variable "node_min_size" {
  description = "Minimum node count for the managed node group."
  type        = number
  default     = 2

  validation {
    condition     = var.node_min_size >= 0
    error_message = "node_min_size cannot be negative."
  }
}

variable "node_desired_size" {
  description = "Desired node count for the managed node group. After creation the autoscaler owns this number; Terraform only sets the starting point."
  type        = number
  default     = 2

  validation {
    condition     = var.node_desired_size >= 0
    error_message = "node_desired_size cannot be negative."
  }
}

variable "node_max_size" {
  description = "Maximum node count for the managed node group."
  type        = number
  default     = 5

  validation {
    condition     = var.node_max_size >= 1
    error_message = "node_max_size must be at least 1."
  }
}

variable "cluster_endpoint_public_access" {
  description = "Expose the Kubernetes API endpoint publicly. Off by default: reach the API from inside the VPC (VPN, bastion, or a runner in the VPC). Turning it on requires cluster_endpoint_public_access_cidrs."
  type        = bool
  default     = false
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public API endpoint. Required when cluster_endpoint_public_access is true; an unrestricted public endpoint is not an option here."
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Retention for the EKS control plane and VPC flow log groups, in days."
  type        = number
  default     = 30

  validation {
    condition     = contains([7, 14, 30, 60, 90, 180, 365], var.log_retention_days)
    error_message = "log_retention_days must be one of the values CloudWatch Logs accepts: 7, 14, 30, 60, 90, 180, 365."
  }
}

variable "tags" {
  description = "Extra tags merged onto every resource, on top of the project and environment tags."
  type        = map(string)
  default     = {}
}
