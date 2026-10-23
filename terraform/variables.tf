variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-2"
}

variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "tc2-eks"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version (matches local kubectl 1.36)"
  type        = string
  default     = "1.36"
}

variable "node_instance_type" {
  description = "EC2 instance type for the worker nodes"
  type        = string
  default     = "t3.small"
}

variable "node_min_size" {
  description = "Minimum nodes (1 node active at all times)"
  type        = number
  default     = 1
}

variable "node_desired_size" {
  description = "Nodes at launch"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum nodes the cluster can scale to"
  type        = number
  default     = 4
}

variable "jenkins_instance_type" {
  description = "EC2 instance type for the Jenkins server"
  type        = string
  default     = "t3.small"
}

variable "jenkins_key_name" {
  description = "Existing EC2 key pair for SSH into Jenkins"
  type        = string
  default     = "tc2-jenkins"
}

variable "my_ip_cidr" {
  description = "Your public IP in CIDR form, for SSH access to Jenkins only"
  type        = string
}
