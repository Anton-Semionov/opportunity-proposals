public without sharing class ProposalProductTriggerHandler {
    public static void recalculateDraftProposalTotals(
        List<Proposal_Product__c> products
    ) {
        Set<Id> proposalIds = new Set<Id>();

        for (Proposal_Product__c product : products) {
            if (product.Proposal__c != null) {
                proposalIds.add(product.Proposal__c);
            }
        }

        if (proposalIds.isEmpty()) {
            return;
        }

        Map<Id, Proposal__c> proposalsById = new Map<Id, Proposal__c>(
            [
                SELECT Id
                FROM Proposal__c
                WHERE Id IN :proposalIds AND Status__c = 'Draft'
            ]
        );

        if (proposalsById.isEmpty()) {
            return;
        }

        // Start at zero so proposals with no products have zero totals.
        for (Proposal__c proposal : proposalsById.values()) {
            proposal.Total_Price__c = 0;
            proposal.Total_Discount__c = 0;
        }

        for (AggregateResult result : [
            SELECT
                Proposal__c proposalId,
                SUM(Total_Line_Price__c) totalPrice,
                SUM(Total_Line_Discount__c) totalDiscount
            FROM Proposal_Product__c
            WHERE Proposal__c IN :proposalsById.keySet()
            GROUP BY Proposal__c
        ]) {
            Id proposalId = (Id) result.get('proposalId');
            Proposal__c proposal = proposalsById.get(proposalId);

            Decimal totalPrice = (Decimal) result.get('totalPrice');
            Decimal totalDiscount = (Decimal) result.get('totalDiscount');

            proposal.Total_Price__c = normalizeTotal(totalPrice);
            proposal.Total_Discount__c = normalizeTotal(totalDiscount);
        }

        update proposalsById.values();
    }

    public static void validateDraftProposalOnUpdate(
        List<Proposal_Product__c> products,
        Map<Id, Proposal_Product__c> oldProductsById
    ) {
        Set<Id> proposalIds = new Set<Id>();

        for (Proposal_Product__c product : products) {
            Proposal_Product__c oldProduct = oldProductsById.get(product.Id);

            if (oldProduct.Proposal__c != null) {
                proposalIds.add(oldProduct.Proposal__c);
            }
            if (product.Proposal__c != null) {
                proposalIds.add(product.Proposal__c);
            }
        }

        Map<Id, Proposal__c> proposalsById = getProposalsById(proposalIds);

        for (Proposal_Product__c product : products) {
            Proposal_Product__c oldProduct = oldProductsById.get(product.Id);
            String oldStatus = getStatus(proposalsById, oldProduct.Proposal__c);
            String newStatus = getStatus(proposalsById, product.Proposal__c);

            if (isNotDraft(oldStatus) || isNotDraft(newStatus)) {
                String lockedStatus = isNotDraft(oldStatus) ? oldStatus : newStatus;
                product.addError(
                    'Action blocked. Proposal Products can only be modified when ' +
                    'their Proposal is in Draft status. Current Proposal status: [' +
                    lockedStatus + '].'
                );
            }
        }
    }

    public static void validateDraftProposalOnDelete(
        List<Proposal_Product__c> products
    ) {
        Set<Id> proposalIds = new Set<Id>();

        for (Proposal_Product__c product : products) {
            if (product.Proposal__c != null) {
                proposalIds.add(product.Proposal__c);
            }
        }

        Map<Id, Proposal__c> proposalsById = getProposalsById(proposalIds);

        for (Proposal_Product__c product : products) {
            String status = getStatus(proposalsById, product.Proposal__c);

            if (isNotDraft(status)) {
                product.addError(
                    'Action blocked. Proposal Products can only be deleted when ' +
                    'their Proposal is in Draft status. Current Proposal status: [' +
                    status + '].'
                );
            }
        }
    }

    /**********************
     *** HELPER METHODS ***
     **********************/

    @TestVisible
    private static Decimal normalizeTotal(Decimal total) {
        return (total == null) ? 0 : total.setScale(2, RoundingMode.HALF_UP);
    }

    private static Map<Id, Proposal__c> getProposalsById(Set<Id> proposalIds) {
        if (proposalIds.isEmpty()) {
            return new Map<Id, Proposal__c>();
        }

        return new Map<Id, Proposal__c>([
            SELECT Id, Status__c
            FROM Proposal__c
            WHERE Id IN :proposalIds
        ]);
    }

    private static String getStatus(
        Map<Id, Proposal__c> proposalsById,
        Id proposalId
    ) {
        Proposal__c proposal = proposalsById.get(proposalId);
        return (proposal == null) ? null : proposal.Status__c;
    }

    private static Boolean isNotDraft(String status) {
        return (status != null) && (status != 'Draft');
    }
}
