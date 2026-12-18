# Opportunity Proposal

Salesforce feature for creating and managing product proposals from an Opportunity record page. The implementation uses a Lightning Web Component (LWC), Apex controller methods, and Apex triggers to calculate proposal pricing and enforce status-based restrictions.

![Opportunity Proposal preview](preview/dynamic_preview.gif)

## Features

- View proposals related to an Opportunity.
- Search products by name and category, select products, and create a proposal.
- Apply the Opportunity discount when present; otherwise use the Account discount, or zero when neither is set.
- Default an omitted product quantity to one and calculate discounted unit prices to two decimal places.
- Recalculate Draft proposal totals when proposal products are inserted, updated, deleted, or undeleted.
- Refresh Opportunity discounts on existing Draft proposal products when the Opportunity's discount changes.
- Send or delete Draft proposals from the component, including bulk actions.
- Restrict Proposal updates/deletes and Proposal Product updates/deletes when their Proposal is not Draft.
- Optionally bypass the Proposal trigger's non-Draft lock with the `Bypass_Proposal_Locking` custom permission.

## Components

| Component | Location | Responsibility |
| --- | --- | --- |
| `opportunityProposals` | `force-app/main/default/lwc/opportunityProposals/` | Opportunity record-page UI for listing, searching, creating, sending, and deleting proposals. |
| `ProposalController` | `force-app/main/default/classes/OpportunityProposals/` | Proposal and product queries, validation, pricing, creation, and Draft-only send/delete actions. |
| `ProposalTrigger` and `ProposalTriggerHandler` | `force-app/main/default/triggers/` and `classes/OpportunityProposals/ProposalTriggerHandler/` | Locks non-Draft Proposals on update/delete unless the custom bypass permission is enabled. |
| `ProposalProductTrigger` and `ProposalProductTriggerHandler` | `force-app/main/default/triggers/` and `classes/OpportunityProposals/ProposalProductTriggerHandler/` | Protects products attached to non-Draft Proposals and recalculates Draft totals. |
| `OpportunityTrigger` and `OpportunityTriggerHandler` | `force-app/main/default/triggers/` and `classes/OpportunityProposals/OpportunityTriggerHandler/` | Reapplies discounts to products on Draft proposals when an Opportunity discount changes. |
| `Bypass_Proposal_Locking` custom permission and permission set | `force-app/main/default/customPermissions/` and `permissionsets/` | Grants the named trigger-bypass permission to assigned users. |

## Data and org prerequisites

The Salesforce custom-object metadata is not included in this repository. Before deploying, ensure the target org contains the custom objects and fields referenced by the Apex code:

- `Proposal__c`: `Opportunity__c`, `Proposal_Number__c`, `Status__c`, `Total_Price__c`, and `Total_Discount__c`.
- `Proposal_Product__c`: `Proposal__c`, `Product__c`, `Quantity__c`, `Unit_Price__c`, `Applied_Discount__c`, `Price_after_Discount__c`, `Total_Line_Price__c`, and `Total_Line_Discount__c`.
- `Product__c`: `Category__c` and `Base_Price__c`.
- `Category__c`: `Description__c`.
- `Opportunity.Discount__c` and `Account.Discount__c`.

The controller assigns the final Proposal Name after insert using the Opportunity name and generated Proposal Number. If the org has a validation rule that prevents Proposal Name changes, it must allow that generated name while rejecting other name changes. For example, a rule can evaluate whether the changed Name differs from:

```text
Opportunity__r.Name & " - [" & Proposal_Number__c & "]"
```

The LWC is exposed on Opportunity record pages. Users need appropriate object, field, and record access to Opportunities, Proposals, Proposal Products, Products, and Categories. The `Bypass_Proposal_Locking` permission bypasses the Proposal trigger's status lock only; it does not grant object permissions or bypass the controller's Draft-only checks for its send/delete actions.

## Deploy

Authenticate to the target org, then deploy the project metadata:

```powershell
sf org login web --alias <org-alias>
sf project deploy start --source-dir force-app\main\default --target-org <org-alias>
```

The object definitions listed above must already exist in the target org or be deployed separately from their metadata source.

## Screenshots

![Screenshot 1](preview/Screenshot%201.png)

![Screenshot 2](preview/Screenshot%202.png)

![Screenshot 3](preview/Screenshot%203.png)

![Screenshot 4](preview/Screenshot%204.png)

![Screenshot 5](preview/Screenshot%205.png)