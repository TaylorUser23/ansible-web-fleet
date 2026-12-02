output "alb_url" {
  description = "Open this in a browser once Ansible has run."
  value       = "http://${aws_lb.web.dns_name}"
}

output "alb_dns_name" {
  description = "Passed to the verify playbook."
  value       = aws_lb.web.dns_name
}

output "web_servers" {
  description = "Name => public IP for each web server."
  value       = { for i in aws_instance.web : i.tags["Name"] => i.public_ip }
}

output "ssh_example" {
  description = "Manual SSH to the first server, if you ever need it."
  value       = "ssh ec2-user@${aws_instance.web[0].public_ip}"
}
