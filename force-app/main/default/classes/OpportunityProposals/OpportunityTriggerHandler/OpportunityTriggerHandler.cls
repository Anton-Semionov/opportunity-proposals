public with sharing class OpportunityTriggerHandler {
    public static void updateDraftProposalsOnDiscountChange(
        List<Opportunity> opportunities
    ) {
        Set<Id> opportunityIds = new Set<Id>();
        for (Opportunity opp : opportunities) {
            opportunityIds.add(opp.Id);
        }

        List<Proposal__c> draftProposals = [
            SELECT Id, Opportunity__c
            FROM Proposal__c
            WHERE Opportunity__c IN :opportunityIds AND Status__c = 'Draft'
        ];

        if (draftProposals.isEmpty()) {
            return;
        }

        Set<Id> draftProposalIds = new Set<Id>();
        for (Proposal__c proposal : draftProposals) {
            draftProposalIds.add(proposal.Id);
        }

        List<Proposal_Product__c> proposalProductsToUpdate = [
            SELECT Id, Proposal__c, Unit_Price__c
            FROM Proposal_Product__c
            WHERE Proposal__c IN :draftProposalIds
        ];

        if (proposalProductsToUpdate.isEmpty()) {
            return;
        }

        Map<Id, Opportunity> opportunitiesById = new Map<Id, Opportunity>(
            [
                SELECT Id, Discount__c, AccountId, Account.Discount__c
                FROM Opportunity
                WHERE Id IN :opportunityIds
            ]
        );

        Map<Id, Decimal> discountByProposalId = new Map<Id, Decimal>();
        for (Proposal__c proposal : draftProposals) {
            Opportunity opp = opportunitiesById.get(proposal.Opportunity__c);
            Decimal discount = opp.Discount__c;
            if (discount == null && opp.AccountId != null) {
                discount = opp.Account.Discount__c;
            }
            discountByProposalId.put(proposal.Id, (discount == null) ? 0 : discount);
        }

        for (Proposal_Product__c proposalProduct : proposalProductsToUpdate) {
            Decimal discount = discountByProposalId.get(proposalProduct.Proposal__c);
            Decimal unitPrice = (proposalProduct.Unit_Price__c == null)
                ? 0
                : proposalProduct.Unit_Price__c;

            proposalProduct.Applied_Discount__c = discount;
            proposalProduct.Price_after_Discount__c = (
                unitPrice * (100 - discount) / 100
            ).setScale(2, RoundingMode.HALF_UP);
        }

        update proposalProductsToUpdate;
    }
}
