variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Used for names and the Project tag that Ansible's inventory filters on."
  type        = string
  default     = "ansible-web-fleet"
}

variable "instance_count" {
  description = "How many web servers to build."
  type        = number
  default     = 8

  validation {
    condition     = var.instance_count >= 1 && var.instance_count <= 20
    error_message = "Keep instance_count between 1 and 20 for this lab."
  }
}

variable "instance_type" {
  description = "EC2 instance type for the web servers."
  type        = string
  default     = "t3.micro"
}

variable "vpc_cidr" {
  description = "CIDR block for the lab VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "my_ip_cidr" {
  description = "Your public IP in CIDR form (e.g. 203.0.113.10/32). Only this address can SSH to the servers."
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0))
    error_message = "my_ip_cidr must be a valid CIDR block, e.g. 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Path to the public key Ansible will use to log in."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}
