variable "subscription_id" {
  description = "Azure subscription to deploy into."
  type        = string
}

variable "name" {
  description = "Short prefix used in resource names."
  type        = string
  default     = "threetier"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "Use 3 to 12 lowercase letters or numbers, starting with a letter."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "canadacentral"
}

variable "admin_cidr" {
  description = "Public IP range allowed to use SSH, in CIDR form."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && !endswith(var.admin_cidr, "/0")
    error_message = "Give a valid range, and not the whole internet."
  }
}

variable "vm_size" {
  description = "VM size for the web and app servers."
  type        = string
  default     = "Standard_B1s"
}

variable "ssh_public_key_path" {
  description = "Public key for the VM admin user."
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "tags" {
  type = map(string)
  default = {
    project    = "azure-three-tier"
    managed_by = "terraform"
  }
}
