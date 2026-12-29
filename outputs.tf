output "app_url" { value = "http://${azurerm_public_ip.web.ip_address}" }
output "web_public_ip" { value = azurerm_public_ip.web.ip_address }
output "app_private_ip" { value = local.app_private_ip }
output "sql_server_fqdn" { value = azurerm_mssql_server.this.fully_qualified_domain_name }
output "ssh_to_app" {
  description = "SSH to the app server through the web server."
  value       = "ssh -J azureuser@${azurerm_public_ip.web.ip_address} azureuser@${local.app_private_ip}"
}
