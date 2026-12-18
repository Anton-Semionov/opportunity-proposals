@IsTest
private class ProposalProductTriggerHandlerTest {
    private static final String ACCOUNT = 'Proposal Trigger Test Account';
    private static final String OPPORTUNITY = 'Proposal Trigger Test Opportunity';
    private static final String PRODUCT = 'Proposal Trigger Test Product';
    private static final String DRAFT_PROPOSAL = 'Draft Proposal';
    private static final String SENT_PROPOSAL = 'Sent Proposal';

    @testSetup
    static void createTestData() {
        // Given
        Account account = new Account(Name = ACCOUNT);
        insert account;

        Opportunity opportunity = new Opportunity(
            Name = OPPORTUNITY,
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            AccountId = account.Id
        );
        insert opportunity;

        Product__c product = new Product__c(Name = PRODUCT, Base_Price__c = 100);
        insert product;

        Proposal__c draftProposal = makeProposal(DRAFT_PROPOSAL, opportunity.Id, 'Draft', null, null);
        Proposal__c sentProposal = makeProposal(SENT_PROPOSAL, opportunity.Id, 'Sent', 77, 8);
        insert new List<Proposal__c>{ draftProposal, sentProposal };

        insert makeProposalProduct(sentProposal.Id, product.Id, 1, 100, 10, 90);
    }

    @IsTest
    static void recalculatesDraftTotalsAfterLineInsertUpdateDeleteAndUndelete() {
        // Given
        Proposal__c draftProposal = getProposal(DRAFT_PROPOSAL);
        Product__c product = getProduct();
        Proposal_Product__c firstLine = makeProposalProduct(draftProposal.Id, product.Id, 2, 100, 10, 90);
        Proposal_Product__c secondLine = makeProposalProduct(draftProposal.Id, product.Id, 1, 50, 20, 40);

        // When
        Test.startTest();
        insert new List<Proposal_Product__c>{ firstLine, secondLine };
        // Then
        assertTotals(draftProposal.Id, 220, 30);

        // When
        firstLine.Quantity__c = 3;
        firstLine.Price_after_Discount__c = 80;
        update firstLine;
        // Then
        assertTotals(draftProposal.Id, 280, 70);

        // When
        delete firstLine;
        // Then
        assertTotals(draftProposal.Id, 40, 10);

        // When
        delete secondLine;
        // Then
        assertTotals(draftProposal.Id, 0, 0);

        // When
        undelete secondLine;
        // Then
        assertTotals(draftProposal.Id, 40, 10);
        Test.stopTest();
    }

    @IsTest
    static void doesNotRecalculateTotalsForInsertedLinesOnNonDraftProposals() {
        // Given
        Proposal__c sentProposal = getProposal(SENT_PROPOSAL);
        Proposal_Product__c line = makeProposalProduct(sentProposal.Id, getProduct().Id, 1, 100, 10, 90);

        // When
        Test.startTest();
        insert line;
        Test.stopTest();

        // Then
        assertTotals(sentProposal.Id, 77, 8);
    }

    @IsTest
    static void blocksUpdatingAndDeletingProductsOnNonDraftProposals() {
        // Given
        Proposal__c sentProposal = getProposal(SENT_PROPOSAL);
        Proposal_Product__c line = getProposalProduct(SENT_PROPOSAL);

        // When
        Test.startTest();
        Database.SaveResult updateResult = Database.update(
            new Proposal_Product__c(Id = line.Id, Quantity__c = 2),
            false
        );
        Database.DeleteResult deleteResult = Database.delete(line, false);
        Test.stopTest();

        // Then
        Assert.isFalse(updateResult.isSuccess());
        Assert.isTrue(
            updateResult.getErrors()[0]
                .getMessage()
                .contains(
                    'can only be modified when their Proposal is in Draft status'
                )
        );
        Assert.isFalse(deleteResult.isSuccess());
        Assert.isTrue(
            deleteResult.getErrors()[0]
                .getMessage()
                .contains(
                    'can only be deleted when their Proposal is in Draft status'
                )
        );
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Proposal_Product__c WHERE Id = :line.Id],
            'A blocked delete must leave the line item in place.'
        );
        assertTotals(sentProposal.Id, 77, 8);
    }

    @IsTest
    static void handlesAnEmptyProductList() {
        // Given
        List<Proposal_Product__c> noProducts = new List<Proposal_Product__c>();

        // When
        Test.startTest();
        ProposalProductTriggerHandler.recalculateDraftProposalTotals(noProducts);
        Test.stopTest();

        // Then
        // Empty input completes without raising an exception.
    }

    @IsTest
    static void handlesEmptyListsInProposalProductValidation() {
        // Given
        List<Proposal_Product__c> noProducts = new List<Proposal_Product__c>();
        Map<Id, Proposal_Product__c> noOldProducts = new Map<Id, Proposal_Product__c>();

        // When
        Test.startTest();
        ProposalProductTriggerHandler.validateDraftProposalOnUpdate(
            noProducts,
            noOldProducts
        );
        ProposalProductTriggerHandler.validateDraftProposalOnDelete(noProducts);
        Test.stopTest();

        // Then
        // Empty validation inputs complete without raising an exception.
    }

    @IsTest
    static void normalizesAggregateTotals() {
        // Given
        Decimal unroundedTotal = 12.345;

        // When
        Decimal nullTotal = ProposalProductTriggerHandler.normalizeTotal(null);
        Decimal roundedTotal = ProposalProductTriggerHandler.normalizeTotal(unroundedTotal);

        // Then
        Assert.areEqual(
            0,
            nullTotal,
            'A missing aggregate total should normalize to zero.'
        );
        Assert.areEqual(
            12.35,
            roundedTotal,
            'A non-null aggregate total should round to two decimal places.'
        );
    }


    /**********************
     *** HELPER METHODS ***
     **********************/

    // Helper methods to make objects for testing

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

    // Helper methods to retrieve test data

    private static Product__c getProduct() {
        return [
            SELECT Id
            FROM Product__c
            WHERE Name = :PRODUCT
            LIMIT 1
        ];
    }

    private static Proposal__c getProposal(String name) {
        return [
            SELECT Id
            FROM Proposal__c
            WHERE Name = :name
            LIMIT 1
        ];
    }

    private static Proposal_Product__c getProposalProduct(String proposalName) {
        return [
            SELECT Id
            FROM Proposal_Product__c
            WHERE Proposal__r.Name = :proposalName
            LIMIT 1
        ];
    }

    // Helper method to assert that the totals on a proposal match expected values
    private static void assertTotals(
        Id proposalId,
        Decimal expectedTotalPrice,
        Decimal expectedTotalDiscount
    ) {
        Proposal__c proposal = [
            SELECT Total_Price__c, Total_Discount__c
            FROM Proposal__c
            WHERE Id = :proposalId
        ];
        Assert.areEqual(expectedTotalPrice, proposal.Total_Price__c);
        Assert.areEqual(expectedTotalDiscount, proposal.Total_Discount__c);
    }
}
