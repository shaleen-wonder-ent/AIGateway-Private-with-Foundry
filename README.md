# Private Azure AI Gateway with Microsoft Foundry

Terraform deploys the standalone Azure AI Gateway with private ingress, outbound VNet integration, and a private Microsoft Foundry GPT-5.1 deployment. No separate API Management instance is created.

`VNet-connected client -> Gateway private endpoint -> AI Gateway -> delegated subnet -> Foundry private endpoint -> GPT-5.1`

Both services disable public network access. The gateway uses managed identity to access Foundry, and clients use Microsoft Entra ID to invoke the `private-chat` alias.

- [Terraform setup and verification](infra/README.md)
- [Networking diagram](docs/networking.md)
- [Editable Draw.io diagram](docs/networking.drawio)

The diagrams use example names and private IPs. Use your Terraform outputs to find the actual hostnames and addresses after deployment.
