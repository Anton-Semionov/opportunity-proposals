public without sharing class ProposalController {
    @AuraEnabled(cacheable=true)
    public static List<Proposal__c> getProposals(Id opportunityId) {
        return [
            SELECT Id, Name, Status__c, Total_Price__c, Total_Discount__c
            FROM Proposal__c 
            WHERE Opportunity__c = :opportunityId
        ];
    }

    @AuraEnabled
    public static void sendProposal(Id proposalId) {
        Proposal__c proposal = getDraftProposal(proposalId);
        proposal.Status__c = 'Sent';
        update proposal;
    }

    @AuraEnabled
    public static void deleteProposal(Id proposalId) {
        delete getDraftProposal(proposalId);
    }

    private static Proposal__c getDraftProposal(Id proposalId) {
        List<Proposal__c> proposals = [
            SELECT Id, Status__c
            FROM Proposal__c
            WHERE Id = :proposalId
            LIMIT 1
        ];

        if (proposals.isEmpty()) {
            throw new AuraHandledException('Proposal not found or access denied.');
        }
        if (proposals[0].Status__c != 'Draft') {
            throw new AuraHandledException('Only draft proposals can be sent or deleted.');
        }
        return proposals[0];
    }

    @AuraEnabled(cacheable=true)
    public static List<Category__c> getCategories() {
        return [
            SELECT Id, Name, Description__c
            FROM Category__c
        ];
    }

    @AuraEnabled
    public static void saveProposal(
        List<Proposal_Product__c> proposalProducts,
        Id opportunityId
    ) {
        if (proposalProducts == null || proposalProducts.isEmpty()) {
            throw new AuraHandledException('Add at least one product to the proposal.');
        }

        Opportunity opp = [
            SELECT Name, Discount__c, AccountId, Account.Discount__c
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];
        Decimal appliedDiscount = opp.Discount__c != null
            ? opp.Discount__c
            : (opp.AccountId != null ? opp.Account.Discount__c : null);
        appliedDiscount = appliedDiscount == null ? 0 : appliedDiscount;

        if (appliedDiscount < 0 || appliedDiscount > 100) {
            throw new AuraHandledException('Discount must be between 0 and 100 percent.');
        }

        Set<Id> productIds = new Set<Id>();
        for (Proposal_Product__c item : proposalProducts) {
            if (item.Product__c == null) {
                throw new AuraHandledException('Each proposal line must have a product.');
            }
            if (item.Quantity__c != null && item.Quantity__c <= 0) {
                throw new AuraHandledException('Product quantity must be greater than zero.');
            }
            productIds.add(item.Product__c);
        }

        Map<Id, Product__c> productsById = new Map<Id, Product__c>([
            SELECT Id, Base_Price__c
            FROM Product__c
            WHERE Id IN :productIds
        ]);

        Proposal__c proposal = new Proposal__c(
            Name = 'Pending Proposal',
            Opportunity__c = opportunityId,
            Status__c = 'Draft'
        );
        insert proposal;

        // Update the proposal name to include the Proposal Number after insertion
        proposal = [
            SELECT Proposal_Number__c
            FROM Proposal__c
            WHERE Id = :proposal.Id
        ];
        proposal.Name = opp.Name + ' - ' + '[' + proposal.Proposal_Number__c + ']';
        update proposal;

        for (Proposal_Product__c product : proposalProducts) {
            Product__c sourceProduct = productsById.get(product.Product__c);
            if (sourceProduct == null || sourceProduct.Base_Price__c == null) {
                throw new AuraHandledException('A selected product is missing its base price.');
            }

            Decimal quantity = product.Quantity__c == null ? 1 : product.Quantity__c;
            Decimal unitPrice = sourceProduct.Base_Price__c;
            Decimal discountedUnitPrice = (
                unitPrice * (100 - appliedDiscount) / 100
            ).setScale(2, RoundingMode.HALF_UP);

            product.Proposal__c = proposal.Id;
            product.Quantity__c = quantity;
            product.Unit_Price__c = unitPrice;
            product.Applied_Discount__c = appliedDiscount;
            product.Price_after_Discount__c = discountedUnitPrice;
        }
        insert proposalProducts;
    }

    @AuraEnabled(cacheable=true)
    public static List<Product__c> searchProducts(Id categoryId, String name) {
        String likeName = '%';
        if (name != null && name.trim().length() > 0) {
            likeName = '%' + String.escapeSingleQuotes(name) + '%';
        }

        if (categoryId == null) {
            return [
                SELECT Id, Name, Category__r.Name, Price_after_discount__c
                FROM Product__c
                WHERE Name LIKE :likeName LIMIT 150
            ];
        } 
        
        return [
            SELECT Id, Name, Category__r.Name, Price_after_discount__c
            FROM Product__c
            WHERE Category__c = :categoryId AND Name LIKE :likeName
            LIMIT 100
        ];
    }
}
