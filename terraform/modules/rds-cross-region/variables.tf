variable "project_name" {
  type = string
}

variable "primary_vpc_id" {
  type = string
}

variable "dr_vpc_id" {
  type = string
}

variable "primary_private_subnet_ids" {
  type = list(string)
}

variable "dr_private_subnet_ids" {
  type = list(string)
}

variable "primary_ecs_sg_id" {
  type = string
}

variable "dr_ecs_sg_id" {
  type = string
}

variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "database_name" {
  type    = string
  default = "appdb"
}

variable "database_username" {
  type    = string
  default = "dbadmin"
}