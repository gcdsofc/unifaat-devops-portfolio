output "instance_id" {
  description = "ID da EC2"
  value       = aws_instance.api.id
}

output "public_ip" {
  description = "IP público da EC2 (secret EC2_HOST do pipeline CD)"
  value       = aws_instance.api.public_ip
}

output "public_dns" {
  description = "DNS público da EC2"
  value       = aws_instance.api.public_dns
}

output "api_url" {
  description = "URL do health check"
  value       = "http://${aws_instance.api.public_dns}:${var.app_port}/health"
}

output "image_uri" {
  description = "Imagem usada no primeiro boot"
  value       = local.image_uri
}
