# Tutorial: Private Azure AI Gateway with Microsoft Foundry

Deploy a private chat endpoint using the standalone **Azure AI Gateway** and a **GPT-5.1 Regional Standard** model in Microsoft Foundry. At the end, a client on your private network can call the `private-chat` alias with a Microsoft Entra token. The gateway reaches the model over Private Link using its own managed identity, without a backend API key.

## 1. What you're deploying

| Component | Purpose |
| --- | --- |
| [Azure AI Gateway](https://ai.gateway.azure.com/docs/what-is-ai-gateway) | The managed service your applications call. It publishes a stable model alias so callers don't need to know the backend deployment name or endpoint. |
| Microsoft Foundry | Hosts the Foundry account, project, and Azure OpenAI model deployment. The deployment is on the account, and the gateway's model provider points to that account. |
| Virtual network (VNet) | Contains the gateway's outbound integration subnet and the two private endpoints. |
| Azure Private DNS | Resolves the gateway and Foundry service names to their private endpoint IPs. |
| Microsoft Entra ID and Azure RBAC | Authorizes the client on the gateway alias and the gateway's managed identity on the Foundry account. |

Terraform creates a `Microsoft.ApiManagement/aigateways` resource. The `Microsoft.ApiManagement` namespace is shared with API Management, but this stack **does not deploy an APIM instance** (`Microsoft.ApiManagement/service`). Azure manages the gateway infrastructure. Public network access is disabled on both services; deployment and configuration still use the Azure Resource Manager control plane.

## 2. How the network works

```text
1. Client -> Gateway private endpoint -> Azure AI Gateway
2. Azure AI Gateway -> Outbound VNet integration -> Foundry private endpoint -> GPT-5.1
```

There are **two HTTPS connections**: the client calls the gateway, and the gateway calls Foundry. The two private endpoints are network interfaces in your VNet, not copies of the managed services. Outbound VNet integration is separate from the gateway's inbound private endpoint.

### VNet and subnets

The defaults create a VNet in East US 2. Use non-overlapping address space if you will connect it to existing networks.

| Network | Example CIDR | What's in it |
| --- | --- | --- |
| `vnet-privateai` | `10.60.0.0/16` | The AI workload VNet. |
| `snet-aigw-integration` | `10.60.0.0/24` | Dedicated outbound gateway integration, delegated to `Microsoft.App/environments` and associated with `nsg-aigw-integration`. |
| `snet-private-endpoints` | `10.60.1.0/24` | `pep-aigw` targets the gateway's `Gateway` group. `pep-foundry` targets the Foundry `account` group. |

### Private DNS

Clients use the **normal HTTPS hostname**, not a raw IP or a `privatelink` hostname. DNS follows the service's alias to the Private DNS zone, where the A record returns a PE IP. Terraform associates each endpoint with its zones through a DNS zone group and links those zones to the VNet.

| Resolution path | Private DNS zone | Example A record IP |
| --- | --- | --- |
| Client to AI Gateway | `privatelink.eastus2-01.ai.gateway.azure.com` | `10.60.1.7` |
| Gateway to Foundry's Cognitive Services hostname | `privatelink.cognitiveservices.azure.com` | `10.60.1.4` |
| Direct Azure OpenAI hostname | `privatelink.openai.azure.com` | `10.60.1.5` |
| Foundry project API hostname | `privatelink.services.ai.azure.com` | `10.60.1.6` |

These are **example** IPs. Azure assigns the endpoint IPs and tells Terraform which DNS zone the gateway actually needs. Don't hard-code the example gateway zone, and don't substitute the APIM zone `privatelink.azure-api.net`.

A client in a peered VNet needs both network reachability and DNS resolution. Peering doesn't share Private DNS zone links by itself. Link the zones to the client VNet or forward DNS queries through an Azure-side resolver. For VPN or ExpressRoute clients, follow the [hybrid Private DNS guidance](https://learn.microsoft.com/azure/private-link/private-endpoint-dns-integration).

See the [Mermaid architecture diagram](docs/networking.md) or the [editable Draw.io diagram](docs/networking.drawio).

## 3. How the Terraform is organized

| File | What to look for |
| --- | --- |
| [infra/providers.tf](infra/providers.tf) | AzureRM manages the network, Foundry, and role assignments. AzAPI manages the standalone gateway and its child resources through Azure Resource Manager. |
| [infra/main.tf](infra/main.tf) | Creates the resource group, VNet, subnets, and integration NSG. `cidrsubnet` derives two `/24` subnets from the `/16` input. |
| [infra/foundry.tf](infra/foundry.tf) | Creates the Foundry account, project, GPT-5.1 deployment, and Foundry private endpoint. Disables public access and Foundry key authentication. |
| [infra/gateway.tf](infra/gateway.tf) | Creates the private gateway and its identity, reads its Private Link DNS zone, creates the gateway PE, grants **Foundry User** on the Foundry account, and publishes the `private-chat` alias after private networking is configured. |
| [infra/modules/private-link](infra/modules/private-link) | Reusable PE, Private DNS zone group, and VNet link configuration. |
| [infra/outputs.tf](infra/outputs.tf) | Supplies the gateway URL, model alias, role scope, and private endpoint IPs. |

## 4. Deploy with Terraform

You need an Azure subscription, the current Azure CLI, and Terraform 1.6 or later (pre-2.0). The deployment identity must be able to create the resource group and its resources, join the delegated subnet, read the gateway's Private Link configuration, and create the Foundry role assignment. Contributor permission alone doesn't let you assign roles.

1. Sign in to the intended tenant and subscription. Replace the two placeholders before running these PowerShell commands:

   ```powershell
   az login --tenant '<tenant-id>'
   az account set --subscription '<subscription-id>'
   az account show --query '{subscription:id,tenant:tenantId}' --output table
   ```

2. Make sure `Microsoft.ApiManagement`, `Microsoft.App`, `Microsoft.CognitiveServices`, and `Microsoft.Network` are registered. Terraform does not register them. The gateway's private ingress and outbound VNet integration are preview features. Check [Private Link access for the subscription](https://ai.gateway.azure.com/docs/networking/request-private-endpoint-access) before applying:

   ```powershell
   az provider list --query "[?contains(['Microsoft.ApiManagement','Microsoft.App','Microsoft.CognitiveServices','Microsoft.Network'], namespace)].{Provider:namespace,State:registrationState}" --output table
   az feature show --namespace Microsoft.Network --name AllowPrivateEndpoints --query properties.state --output tsv
   ```

   Expect `Registered` for the feature. If a provider is missing or Private Link is not enabled for the subscription, resolve that before deploying. Don't enable public access as a workaround.

3. From the repository root, create a local variables file. Replace the subscription and tenant placeholders in your copy. Choose a unique `name_prefix` if you're deploying multiple instances and check the region for gateway and model availability and quota.

   ```powershell
   Set-Location .\infra
   Copy-Item .\terraform.tfvars.example .\terraform.tfvars
   ```

4. Initialize Terraform, validate, and save the plan:

   ```powershell
   terraform init
   terraform validate
   terraform plan -out private-ai.tfplan
   ```

   Review the proposed resources and the subscription before applying. This creates billable resources; check [gateway pricing](https://techcommunity.microsoft.com/blog/IntegrationsonAzureBlog/azure-ai-gateway-is-now-generally-available-ship-faster-stay-in-control/4572644), Private Link and DNS costs, and model usage rates. On a fresh deployment, expect additions, not replacements or deletions.

5. Apply the reviewed plan. Keep local Terraform state, variable files, and saved plans out of source control. Use your organization's approved remote state backend for shared deployments.

   ```powershell
   terraform apply private-ai.tfplan
   terraform output -raw chat_completions_url
   terraform output -raw model_alias
   terraform output -json private_endpoint_ips
   ```

## 5. Grant the caller access

The gateway's system-assigned identity already has the **Foundry User** role on the new Foundry account. That role is for **gateway to Foundry** requests; it doesn't give application callers access to the gateway. Give the intended caller **AI Gateway Models User** on the `private-chat` alias.

In the [AI Gateway portal](https://ai.gateway.azure.com), open the gateway's Entra ID access settings and select the `private-chat` alias as the scope. Prefer an Entra group or workload identity for applications. Alternatively, run this from the deployment directory as an identity permitted to assign roles:

```powershell
$aliasScope = terraform output -raw model_alias_id
az role assignment create --assignee-object-id '<caller-object-id>' `
  --assignee-principal-type User --role 'AI Gateway Models User' --scope $aliasScope
```

Use the caller's Entra **object ID**. Change the principal type to `Group` or `ServicePrincipal` to match the intended caller. Allow time for the role assignment to propagate. Direct access to the Foundry project requires a separate Foundry role.

## 6. Verify private connectivity and make a request

1. In Azure, confirm both private endpoint connections are **Approved** and public network access on the gateway and Foundry is **Disabled**. From the deployment directory, you can check the gateway and PE connections with:

   ```powershell
   $rg = terraform output -raw resource_group_name
   $gatewayId = terraform output -raw gateway_id
   az rest --method get --url "https://management.azure.com${gatewayId}?api-version=2026-11-01" `
     --query 'properties.{State:provisioningState,PublicAccess:publicNetworkAccess,IntegrationSubnet:backend.subnet.id}'
   az network private-endpoint list --resource-group $rg `
     --query '[].{Endpoint:name,Status:privateLinkServiceConnections[0].privateLinkServiceConnectionState.status}' --output table
   ```

2. Use a client that can route to the VNet **and** resolve its private DNS. This stack doesn't provision a VM, VPN, or peering. Use an already connected client or add a separate workload subnet for a test VM; don't use the dedicated gateway integration subnet for the VM.

   From the deployment machine, read `terraform output -raw chat_completions_url` and `terraform output -raw foundry_provider_endpoint`. On the private client, use those values without copying Terraform state:

   ```powershell
   $url = '<chat_completions_url>'
   $foundryUrl = '<foundry_provider_endpoint>'
   Resolve-DnsName -Name ([uri]$url).Host -Type A
   Resolve-DnsName -Name ([uri]$foundryUrl).Host -Type A
   Test-NetConnection -ComputerName ([uri]$url).Host -Port 443
   ```

   Compare the results with the A records in the corresponding Private DNS zones. Both service names should resolve to PE IPs, and TCP 443 to the gateway should succeed. `private_endpoint_ips` returns the primary IP of each PE; the Foundry PE can have multiple A records.

3. From that private client, sign in with Azure CLI as the permitted user and send a chat request. The `model` field is the **gateway alias**, not the Foundry deployment name.

   ```powershell
   $token = az account get-access-token --scope 'https://ai.gateway.azure.com/Data.All' `
     --query accessToken --output tsv
   if ($LASTEXITCODE -ne 0 -or -not $token) { throw 'Could not get an AI Gateway token.' }

   try {
     $body = @{
       model = 'private-chat'
       messages = @(@{ role = 'user'; content = 'Reply with OK.' })
       max_completion_tokens = 512
     } | ConvertTo-Json -Depth 4

     $reply = Invoke-RestMethod -Uri $url -Method Post -ContentType 'application/json' `
       -Headers @{ Authorization = "Bearer $token" } -Body $body
     $reply.choices[0].message.content
   } finally {
     Remove-Variable token
   }
   ```

   A successful completion verifies the two legs together: the client reached the private gateway, and the gateway authenticated to Foundry and called the model. For a negative test, repeat the authenticated request from a client with no private path to the gateway. It must not return a completion. Verify the public-access setting explicitly; a DNS failure or missing token alone does not prove that public access is disabled.

| Symptom | First check |
| --- | --- |
| Public IP, `NXDOMAIN`, or TCP timeout | Private DNS zone links, A records, forwarding, and routing to the PE IP. |
| `401` or `403` on a private request | Token audience, tenant, and **AI Gateway Models User** on the alias. If the call reached Foundry, check the gateway's managed identity and its **Foundry User** assignment. |
| `404` | Use the `chat_completions_url` output and `model = 'private-chat'`. Check that gateway provider, model, and alias all provisioned. |
| `429` | Model deployment capacity, regional quota, or applicable rate limits. |
| Gateway private endpoint fails to create | Check preview access, gateway region, provider registration, and the permissions to create and approve the connection. |

## 7. Optional: Route both legs through a hub firewall

The base stack has **no firewall or NVA**. In a hub-and-spoke setup, add the hub next hop **before** each PE, not between the PE and its Azure service:

```text
Client -> Hub firewall -> Gateway PE -> AI Gateway
AI Gateway -> Integration subnet -> Hub firewall -> Foundry PE -> Foundry
```

- Use explicit routes to each target PE IP (for example, `/32` routes) on the client and gateway integration subnets, with the firewall's private IP or NVA HA VIP as next hop. The route for the Foundry leg targets the IP of `foundry_provider_endpoint`, not necessarily the OpenAI hostname's IP. A `0.0.0.0/0` route alone does not override PE routes.
- Enable [private endpoint route-table policies](https://learn.microsoft.com/azure/private-link/disable-private-endpoint-network-policy) on the subnet that hosts the PEs. The base configuration leaves them disabled. Allow forwarded traffic on peering and make sure both connections have symmetric return paths. For Azure Firewall or an NVA, follow the [Private Link inspection and SNAT guidance](https://learn.microsoft.com/azure/private-link/inspect-traffic-with-azure-firewall).
- Keep DNS pointing to the **PE IPs**, not the firewall. Confirm both flows in firewall logs, especially the outbound path from the delegated integration subnet, before treating the firewall as an enforced control.

## 8. Clean up a tutorial deployment

If nothing else uses this stack, preview removal from the same deployment directory and state:

```powershell
terraform plan -destroy -out private-ai-destroy.tfplan
```

Only after reviewing the deletions, run `terraform apply private-ai-destroy.tfplan`. This removes the Terraform-managed gateway, model deployment, Foundry project and account, and network. Retain state until teardown is verified. Any manually created client or network connectivity may need separate cleanup.
