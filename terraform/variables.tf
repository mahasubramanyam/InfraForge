variable "ssh_user" {
  description = "Administrative user provisioned on WEB02 by Vagrant"
  type        = string
  default     = "infra"
}

variable "web02_ip_file" {
  description = "Path to the file containing WEB02's verified static host-only IP"
  type        = string
  default     = ""
}
