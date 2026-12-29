locals {
  image = {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
  app_private_ip = "10.30.2.10"
}

# ---------- Web tier: nginx, the only server with a public IP ----------
resource "azurerm_public_ip" "web" {
  name                = "pip-${var.name}-web"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "web" {
  name                = "nic-${var.name}-web"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.web.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.web.id
  }
}

resource "azurerm_linux_virtual_machine" "web" {
  name                  = "vm-${var.name}-web"
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  size                  = var.vm_size
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.web.id]
  tags                  = var.tags

  custom_data = base64encode(templatefile("${path.module}/cloud-init/web.yaml", {
    app_private_ip = local.app_private_ip
  }))

  admin_ssh_key {
    username   = "azureuser"
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  source_image_reference {
    publisher = local.image.publisher
    offer     = local.image.offer
    sku       = local.image.sku
    version   = local.image.version
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  depends_on = [azurerm_subnet_network_security_group_association.web]
}

# ---------- Application tier: Flask API, private only ----------
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.name}-app"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags
}

resource "azurerm_role_assignment" "app_kv" {
  scope                = azurerm_key_vault_secret.sql.resource_versionless_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_network_interface" "app" {
  name                = "nic-${var.name}-app"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.app_private_ip
  }
}

resource "azurerm_linux_virtual_machine" "app" {
  name                  = "vm-${var.name}-app"
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  size                  = var.vm_size
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.app.id]
  tags                  = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init/app.yaml", {
    app_py       = filebase64("${path.module}/app/app.py")
    requirements = filebase64("${path.module}/app/requirements.txt")
    client_id    = azurerm_user_assigned_identity.app.client_id
    vault_url    = azurerm_key_vault.this.vault_uri
    sql_server   = azurerm_mssql_server.this.fully_qualified_domain_name
    sql_user     = azurerm_mssql_server.this.administrator_login
  }))

  admin_ssh_key {
    username   = "azureuser"
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  source_image_reference {
    publisher = local.image.publisher
    offer     = local.image.offer
    sku       = local.image.sku
    version   = local.image.version
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  # cloud-init needs the internet route, the database and the secret on first boot.
  depends_on = [
    azurerm_subnet_nat_gateway_association.app,
    azurerm_nat_gateway_public_ip_association.this,
    azurerm_subnet_network_security_group_association.app,
    azurerm_private_endpoint.sql,
    azurerm_private_dns_zone_virtual_network_link.sql,
    azurerm_mssql_database.notes,
    azurerm_role_assignment.app_kv,
  ]
}
