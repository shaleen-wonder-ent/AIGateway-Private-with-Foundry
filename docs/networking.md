# Private AI Gateway + Foundry

`Example deployment` | East US 2

```mermaid
graph TB
    CLIENT["VNet-connected client"]

    subgraph VNET["VNet: vnet-privateai | 10.60.0.0/16"]
        subgraph ENDPOINTS["snet-private-endpoints | 10.60.1.0/24"]
            GW_PE["AI Gateway PE: pep-aigw<br/>10.60.1.7"]
            FOUNDRY_PE["Foundry PE: pep-foundry<br/>Cognitive Services: 10.60.1.4<br/>OpenAI: 10.60.1.5<br/>Foundry project: 10.60.1.6"]
        end
        subgraph INTEGRATION["snet-aigw-integration | 10.60.0.0/24"]
            EGRESS["Outbound VNet integration<br/>Delegated: Microsoft.App/environments<br/>NSG: nsg-aigw-integration"]
        end
    end

    GATEWAY["Azure AI Gateway (SaaS)<br/>aigw-privateai-example<br/>Alias: private-chat<br/>Public access: Disabled"]
    FOUNDRY["Microsoft Foundry<br/>ai-privateai-example / proj-privateai<br/>GPT-5.1 Regional Standard<br/>Public access: Disabled"]

    subgraph DNS["Azure Private DNS | linked to vnet-privateai"]
        GW_DNS["privatelink.eastus2-01.ai.gateway.azure.com<br/>example-gateway = 10.60.1.7"]
        FOUNDRY_DNS["A record: ai-privateai-example<br/>privatelink.cognitiveservices.azure.com = 10.60.1.4<br/>privatelink.openai.azure.com = 10.60.1.5<br/>privatelink.services.ai.azure.com = 10.60.1.6"]
    end

    CLIENT ==>|"1. HTTPS :443"| GW_PE
    GW_PE ==>|"2. Private Link"| GATEWAY
    GATEWAY ==>|"3. VNet integration"| EGRESS
    EGRESS ==>|"4. HTTPS :443 + managed identity<br/>10.60.1.4"| FOUNDRY_PE
    FOUNDRY_PE ==>|"5. Private Link"| FOUNDRY

    GW_DNS -.->|"A record"| GW_PE
    FOUNDRY_DNS -.->|"A records"| FOUNDRY_PE

    classDef service fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef endpoint fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef dns fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef client fill:#f1f5f9,stroke:#64748b,color:#0f172a
    class GATEWAY,FOUNDRY service
    class GW_PE,FOUNDRY_PE,EGRESS endpoint
    class GW_DNS,FOUNDRY_DNS dns
    class CLIENT client
    style VNET fill:#eff6ff,stroke:#2563eb,stroke-width:2px,color:#172554
    style ENDPOINTS fill:#f0fdfa,stroke:#0f766e,color:#134e4a
    style INTEGRATION fill:#f0fdfa,stroke:#0f766e,color:#134e4a
    style DNS fill:#f5f3ff,stroke:#7c3aed,color:#2e1065
    linkStyle 0,1,2,3,4 stroke:#2563eb
    linkStyle 5,6 stroke:#7c3aed
```
