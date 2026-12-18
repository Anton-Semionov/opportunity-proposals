@IsTest
private class OpportunityTriggerHandlerTest {
    private static final String NO_DRAFT_PROPOSAL_OPPORTUNITY = 'Opportunity Without Draft Proposal';
    private static final String EMPTY_DRAFT_PROPOSAL_OPPORTUNITY = 'Opportunity With Empty Draft Proposal';
    private static final String EXPLICIT_DISCOUNT_OPPORTUNITY = 'Opportunity Explicit Discount';
    private static final String ACCOUNT_DISCOUNT_OPPORTUNITY = 'Opportunity Account Discount';
    private static final String NULL_PRICE_OPPORTUNITY = 'Opportunity Null Price Test';
    private static final String ACCOUNT = 'Opportunity Handler Test Account';
    private static final String PRODUCT = 'Opportunity Handler Test Product';
    private static final String EMPTY_DRAFT_PROPOSAL = 'Empty Draft Proposal';
    private static final String EXPLICIT_DISCOUNT_PROPOSAL = 'Draft With Explicit Discount';
    private static final String ACCOUNT_DISCOUNT_PROPOSAL = 'Draft With Account Discount';
    private static final String SENT_PROPOSAL = 'Sent Proposal';
    private static final String NULL_PRICE_PROPOSAL = 'Draft Proposal With Null Unit Price';

    @testSetup
    static void createTestData() {
        // Given
        Account account = new Account(Name = ACCOUNT, Discount__c = 10);
        insert account;

        List<Opportunity> opportunities = new List<Opportunity>{
            makeOpportunity(NO_DRAFT_PROPOSAL_OPPORTUNITY, account.Id, 5),
            makeOpportunity(EMPTY_DRAFT_PROPOSAL_OPPORTUNITY, account.Id, 5),
            makeOpportunity(EXPLICIT_DISCOUNT_OPPORTUNITY, account.Id, 10),
            makeOpportunity(ACCOUNT_DISCOUNT_OPPORTUNITY, account.Id, 20),
            makeOpportunity(NULL_PRICE_OPPORTUNITY, account.Id, 10)
        };
        insert opportunities;

        Map<String, Id> opportunityIdsByName = new Map<String, Id>();
        for (Opportunity opportunity : opportunities) {
            opportunityIdsByName.put(opportunity.Name, opportunity.Id);
        }

        Product__c product = new Product__c(Name = PRODUCT, Base_Price__c = 100);
        insert product;

        List<Proposal__c> proposals = new List<Proposal__c>{
            makeProposal(EMPTY_DRAFT_PROPOSAL, opportunityIdsByName.get(EMPTY_DRAFT_PROPOSAL_OPPORTUNITY), 'Draft', 25, 5),
            makeProposal(SENT_PROPOSAL, opportunityIdsByName.get(EXPLICIT_DISCOUNT_OPPORTUNITY), 'Sent', 90, 10),
            makeProposal(EXPLICIT_DISCOUNT_PROPOSAL, opportunityIdsByName.get(EXPLICIT_DISCOUNT_OPPORTUNITY), 'Draft', null, null),
            makeProposal(ACCOUNT_DISCOUNT_PROPOSAL, opportunityIdsByName.get(ACCOUNT_DISCOUNT_OPPORTUNITY), 'Draft', null, null),
            makeProposal(NULL_PRICE_PROPOSAL, opportunityIdsByName.get(NULL_PRICE_OPPORTUNITY), 'Draft', null, null)
        };
        insert proposals;

        Map<String, Id> proposalIdsByName = new Map<String, Id>();
        for (Proposal__c proposal : proposals) {
            proposalIdsByName.put(proposal.Name, proposal.Id);
        }

        insert new List<Proposal_Product__c>{
            makeProposalProduct(proposalIdsByName.get(EXPLICIT_DISCOUNT_PROPOSAL), product.Id, 2, 100, 10, 90),
            makeProposalProduct(proposalIdsByName.get(ACCOUNT_DISCOUNT_PROPOSAL), product.Id, 1, 100, 20, 80),
            makeProposalProduct(proposalIdsByName.get(SENT_PROPOSAL), product.Id, 1, 100, 10, 90),
            makeProposalProduct(proposalIdsByName.get(NULL_PRICE_PROPOSAL), product.Id, 1, null, 10, 0)
        };
    }

    @IsTest
    static void doesNotThrowExceptionDuringDiscountUpdateWhenOpportunityHasNoDraftProposal() {
        // Given
        Opportunity oppWithoutDraftProposal = getOpportunity(NO_DRAFT_PROPOSAL_OPPORTUNITY);

        // When
        Test.startTest();
        oppWithoutDraftProposal.Discount__c = 10;
        update oppWithoutDraftProposal;
        Test.stopTest();
    }

    @IsTest
    static void doesNotUpdateTotalsForDraftProposalWithoutProposalProductsAfterOpportunityDiscountUpdate() {
        // Given
        Opportunity oppWithEmptyDraftProposal = getOpportunity(EMPTY_DRAFT_PROPOSAL_OPPORTUNITY);

        // When
        Test.startTest();
        oppWithEmptyDraftProposal.Discount__c = 20;
        update oppWithEmptyDraftProposal;
        Test.stopTest();

        // Then
        Proposal__c emptyDraftProposal = getProposal(EMPTY_DRAFT_PROPOSAL);
        Assert.areEqual(
            25,
            emptyDraftProposal.Total_Price__c,
            'The Total Price of the Draft Proposal without any Proposal Products should remain unchanged when the Opportunity Discount is updated.'
        );
        Assert.areEqual(
            5,
            emptyDraftProposal.Total_Discount__c,
            'The Total Discount of the Draft Proposal without any Proposal Products should remain unchanged when the Opportunity Discount is updated.'
        );
    }

    @IsTest
    static void testsUpdateOpportunityDiscounts() {
        // Given
        Opportunity explicitDiscountOpportunity = getOpportunity(EXPLICIT_DISCOUNT_OPPORTUNITY);
        Opportunity accountDiscountOpportunity = getOpportunity(ACCOUNT_DISCOUNT_OPPORTUNITY);
        List<Opportunity> opportunities = new List<Opportunity>{
            explicitDiscountOpportunity,
            accountDiscountOpportunity
        };

        Proposal__c explicitDiscountProposal = getProposal(EXPLICIT_DISCOUNT_PROPOSAL);
        Proposal__c accountDiscountProposal = getProposal(ACCOUNT_DISCOUNT_PROPOSAL);
        Proposal__c sentProposal = getProposal(SENT_PROPOSAL);
        List<Proposal__c> proposals = new List<Proposal__c>{
            explicitDiscountProposal,
            accountDiscountProposal,
            sentProposal
        };

        // When
        Test.startTest();
        explicitDiscountOpportunity.Discount__c = 25;
        accountDiscountOpportunity.Discount__c = null;
        update opportunities;
        Test.stopTest();

        // Then
        Map<Id, Proposal_Product__c> proposalProductsByProposalId = new Map<Id, Proposal_Product__c>();
        for (Proposal_Product__c proposalProduct : [
            SELECT Proposal__c, Applied_Discount__c, Price_after_Discount__c
            FROM Proposal_Product__c
            WHERE Proposal__c IN :proposals
        ]) {
            proposalProductsByProposalId.put(proposalProduct.Proposal__c, proposalProduct);
        }

        Assert.areEqual(
            25,
            proposalProductsByProposalId.get(explicitDiscountProposal.Id).Applied_Discount__c,
            'Explicit discount Proposal Product should have its Applied Discount updated.'
        );
        Assert.areEqual(
            75,
            proposalProductsByProposalId.get(explicitDiscountProposal.Id).Price_after_Discount__c,
            'Explicit discount Proposal Product should have its Price after Discount recalculated.'
        );
        Assert.areEqual(
            10,
            proposalProductsByProposalId.get(accountDiscountProposal.Id).Applied_Discount__c,
            'Account discount Proposal Product should have its Applied Discount updated.'
        );
        Assert.areEqual(
            90,
            proposalProductsByProposalId.get(accountDiscountProposal.Id).Price_after_Discount__c,
            'Account discount Proposal Product should have its Price after Discount recalculated.'
        );

        // Negative tests to ensure that proposal products for the 'Sent' proposals are not recalculated
        Assert.areEqual(
            10,
            proposalProductsByProposalId.get(sentProposal.Id).Applied_Discount__c,
            'Applied Discount for Proposal Product for the Sent proposals should not be updated.'
        );
        Assert.areEqual(
            90,
            proposalProductsByProposalId.get(sentProposal.Id).Price_after_Discount__c,
            'Price after Discount for Proposal Product for the Sent proposals should not be recalculated.'
        );

        Map<Id, Proposal__c> proposalsById = new Map<Id, Proposal__c>(
            [
                SELECT Id, Total_Price__c, Total_Discount__c
                FROM Proposal__c
                WHERE Id IN :proposals
            ]
        );
        Assert.areEqual(
            150,
            proposalsById.get(explicitDiscountProposal.Id).Total_Price__c,
            'Explicit discount Draft proposal Total Price should be recalculated based on explicit discount.'
        );
        Assert.areEqual(
            50,
            proposalsById.get(explicitDiscountProposal.Id).Total_Discount__c,
            'Explicit discount Draft proposal Total Discount should be recalculated based on explicit discount.'
        );
        Assert.areEqual(
            90,
            proposalsById.get(accountDiscountProposal.Id).Total_Price__c,
            'Account discount Draft proposal Total Price should be recalculated based on account discount.'
        );
        Assert.areEqual(
            10,
            proposalsById.get(accountDiscountProposal.Id).Total_Discount__c,
            'Account discount Draft proposal Total Discount should be recalculated based on account discount.'
        );
        
        // Negative tests to ensure that the 'Sent' proposals are not recalculated
        Assert.areEqual(
            90,
            proposalsById.get(sentProposal.Id).Total_Price__c,
            'Sent proposal Total Price should remain unchanged.'
        );
        Assert.areEqual(
            10,
            proposalsById.get(sentProposal.Id).Total_Discount__c,
            'Sent proposal Total Discount should remain unchanged.'
        );
    }

    @IsTest
    static void treatsNullUnitPriceAsZeroWhenDiscountChanges() {
        // Given
        Opportunity opportunity = getOpportunity(NULL_PRICE_OPPORTUNITY);

        // When
        Test.startTest();
        opportunity.Discount__c = 25;
        update opportunity;
        Test.stopTest();

        // Then
        Proposal_Product__c proposalProduct = getProposalProduct(NULL_PRICE_PROPOSAL);
        Assert.areEqual(25, proposalProduct.Applied_Discount__c);
        Assert.areEqual(0, proposalProduct.Price_after_Discount__c);
    }


    /**********************
     *** HELPER METHODS ***
     **********************/

    // Helper methods to make objects for testing

    private static Opportunity makeOpportunity(
        String name,
        Id accountId,
        Decimal discount
    ) {
        return new Opportunity(
            Name = name,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = accountId,
            Discount__c = discount
        );
    }

    private static Proposal__c makeProposal(
        String name,
        Id opportunityId,
        String status,
        Decimal totalPrice,
        Decimal totalDiscount
    ) {
        return new Proposal__c(
            Name = name,
            Opportunity__c = opportunityId,
            Status__c = status,
            Total_Price__c = totalPrice,
            Total_Discount__c = totalDiscount
        );
    }

    private static Proposal_Product__c makeProposalProduct(
        Id proposalId,
        Id productId,
        Decimal quantity,
        Decimal unitPrice,
        Decimal appliedDiscount,
        Decimal priceAfterDiscount
    ) {
        return new Proposal_Product__c(
            Proposal__c = proposalId,
            Product__c = productId,
            Quantity__c = quantity,
            Unit_Price__c = unitPrice,
            Applied_Discount__c = appliedDiscount,
            Price_after_Discount__c = priceAfterDiscount
        );
    }

    // Helper methods to retrieve test data by name

    private static Opportunity getOpportunity(String name) {
        return [
            SELECT Id, Discount__c
            FROM Opportunity
            WHERE Name = :name
            LIMIT 1
        ];
    }

    private static Proposal__c getProposal(String name) {
        return [
            SELECT Id, Total_Price__c, Total_Discount__c
            FROM Proposal__c
            WHERE Name = :name
            LIMIT 1
        ];
    }

    private static Proposal_Product__c getProposalProduct(String proposalName) {
        return [
            SELECT Id, Applied_Discount__c, Price_after_Discount__c
            FROM Proposal_Product__c
            WHERE Proposal__r.Name = :proposalName
            LIMIT 1
        ];
    }
}
