# Private Microsoft Foundry and Azure AI Gateway

**Client → Azure AI Gateway private endpoint → VNet integration → Foundry private endpoint → GPT-5.1.**

The stack creates the standalone [Azure AI Gateway SaaS](https://ai.gateway.azure.com/docs/what-is-ai-gateway) (`Microsoft.ApiManagement/aigateways`), not a separate API Management instance. It also creates a Foundry account and project and a GPT-5.1 Regional Standard deployment in East US 2. Public network access is disabled on both services.

The gateway's system-assigned identity has the **Foundry User** role scoped to its Foundry account. Clients call the `private-chat` alias using Microsoft Entra ID and a runtime role. Terraform does not create or store API keys. The gateway's private DNS zone is read from its Private Link configuration rather than assumed from its region.

## Plan and deploy

- Sign in to the target Microsoft Entra tenant with Azure CLI. The deployment identity needs permission to create the resource group and resources, join the subnet, read gateway Private Link configuration, and assign roles.
- Register `Microsoft.ApiManagement`, `Microsoft.App`, `Microsoft.CognitiveServices`, and `Microsoft.Network` if needed. Terraform does not register providers.
- AI Gateway private ingress and VNet integration are in preview. Inbound Private Link requires [subscription approval](https://ai.gateway.azure.com/docs/networking/request-private-endpoint-access). Check it with `az feature show --namespace Microsoft.Network --name AllowPrivateEndpoints --query properties.state --output tsv`; expect `Registered`.
- Copy [terraform.tfvars.example](terraform.tfvars.example) to `terraform.tfvars` and replace the subscription and tenant placeholders. Check that `vnet_cidr` (`10.60.0.0/16` by default) does not overlap networks you'll connect.
- Private Link, Private DNS, and model usage are billed separately. Microsoft [announced](https://techcommunity.microsoft.com/blog/IntegrationsonAzureBlog/azure-ai-gateway-is-now-generally-available-ship-faster-stay-in-control/4572644) that paid gateway billing starts January 1, 2027, with a US$500/month tier above the free allowance.

From this directory:

```powershell
terraform init
terraform validate
terraform plan -out private-ai.tfplan
```

Review the plan before running `terraform apply private-ai.tfplan`. Keep local state and plan files private, or use your organization's approved remote state backend. The stack does not provision a VPN, VNet peering, test client, or Foundry agent services.

## Verify from a private client

1. In the [AI Gateway portal](https://ai.gateway.azure.com), grant **AI Gateway Models User** on `private-chat` to the caller (prefer an Entra group or managed identity). `terraform output -raw model_alias_id` returns the exact role assignment scope. Azure management permissions alone don't grant model access.
2. From a client on the VNet or on a connected network, check both hostnames resolve to their respective private endpoint IPs:

   ```powershell
   $url = terraform output -raw chat_completions_url
   $foundry = terraform output -raw foundry_provider_endpoint
   terraform output -json private_endpoint_ips
   Resolve-DnsName -Name ([uri]$url).Host -Type A
   Resolve-DnsName -Name ([uri]$foundry).Host -Type A
   ```

   Peering alone does not share DNS. Link the private zones to the client VNet or configure forwarding through an Azure-side resolver for hybrid or custom DNS.
3. From that client, with Azure CLI signed in as a permitted user, send a small request:

   ```powershell
   $token = az account get-access-token --scope 'https://ai.gateway.azure.com/Data.All' --query accessToken -o tsv
   if ($LASTEXITCODE -ne 0 -or -not $token) { throw 'Could not get an AI Gateway token.' }
   try {
     $body = @{
       model = (terraform output -raw model_alias)
       messages = @(@{ role = 'user'; content = 'Reply with OK.' })
       max_completion_tokens = 256
     } | ConvertTo-Json -Depth 4
     $reply = Invoke-RestMethod -Uri $url -Method Post -ContentType 'application/json' `
       -Headers @{ Authorization = "Bearer $token" } -Body $body
     $reply.choices[0].message.content
   } finally {
     Remove-Variable token
   }
   ```

   A gateway `403` from inside the VNet can mean the runtime role is missing or hasn't propagated. If Foundry rejects the gateway's identity, check its Foundry User assignment. Direct Foundry project access requires its own RBAC grant.
4. Confirm gateway and Foundry public network access are both `Disabled`. A properly authenticated request made via the gateway's public IP must be blocked. A missing token or a failed DNS lookup alone doesn't prove public access is blocked.
