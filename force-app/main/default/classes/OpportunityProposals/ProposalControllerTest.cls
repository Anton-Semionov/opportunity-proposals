@IsTest
private class ProposalControllerTest {
    private static final String ACCOUNT = 'Proposal Test Account';
    private static final String CATEGORY = 'Proposal Test Category';
    private static final String CATEGORY_DESCRIPTION = 'Products for proposal tests';
    private static final String OPPORTUNITY = 'Proposal Test Opportunity';
    private static final String OPPORTUNITY_WITH_DISCOUNT = 'Proposal Opportunity With Discount';
    private static final String MOBILE_PHONE_PRODUCT = 'Mobile Phone';
    private static final String ACCESSORY_PRODUCT = 'Proposal Test Accessory';
    private static final String MISSING_PRICE_PRODUCT = 'Proposal Test Missing Price';
    private static final String NO_DISCOUNT_ACCOUNT = 'Proposal No Discount Account';
    private static final String NO_DISCOUNT_OPPORTUNITY = 'Proposal No Discount Opportunity';
    private static final String HIGH_DISCOUNT_OPPORTUNITY = 'Proposal Invalid High Discount Opportunity';
    private static final String NEGATIVE_DISCOUNT_OPPORTUNITY = 'Proposal Invalid Negative Discount Opportunity';
    private static final String RELATED_PROPOSAL = 'Related Proposal';
    private static final String OTHER_PROPOSAL = 'Other Proposal';
    private static final String DRAFT_TO_SEND = 'Draft to Send';
    private static final String DRAFT_TO_DELETE = 'Draft to Delete';
    private static final String ALREADY_SENT_PROPOSAL = 'Already Sent';
    private static final String MOBILE_PHONE_SEARCH_TERM = 'Mobile Phone';
    private static final String NO_MATCH_SEARCH_TERM = 'No matching product';
    private static final String DRAFT_STATUS = 'Draft';
    private static final String SENT_STATUS = 'Sent';

    @testSetup
    static void createTestData() {
        // Given
        Account account = new Account(Name = ACCOUNT, Discount__c = 10);
        insert account;

        insert new List<Opportunity>{
            makeOpportunity(OPPORTUNITY, account.Id, null),
            makeOpportunity(OPPORTUNITY_WITH_DISCOUNT, account.Id, 25)
        };

        Category__c category = new Category__c(
            Name = CATEGORY,
            Description__c = CATEGORY_DESCRIPTION
        );
        insert category;

        insert new List<Product__c>{
            makeProduct(MOBILE_PHONE_PRODUCT, category.Id, 100),
            makeProduct(ACCESSORY_PRODUCT, category.Id, 19.99),
            makeProduct(MISSING_PRICE_PRODUCT, category.Id, null)
        };
    }

    @IsTest
    static void getProposalsReturnsOnlyRecordsForTheSpecificOpportunity() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY);
        Opportunity otherOpportunity = getOpportunity(OPPORTUNITY_WITH_DISCOUNT);
        insert new List<Proposal__c>{
            makeProposal(RELATED_PROPOSAL, opportunity.Id, DRAFT_STATUS, null, null),
            makeProposal(OTHER_PROPOSAL, otherOpportunity.Id, SENT_STATUS, null, null)
        };

        // When
        Test.startTest();
        List<Proposal__c> proposals = ProposalController.getProposals(opportunity.Id);
        Test.stopTest();

        // Then
        Assert.areEqual(1, proposals.size());
        Assert.areEqual(RELATED_PROPOSAL, proposals[0].Name);
        Assert.areEqual(DRAFT_STATUS, proposals[0].Status__c);
    }

    @IsTest
    static void getCategoriesAndSearchProductsApplyFilters() {
        // Given
        Category__c category = getCategory();

        // When
        Test.startTest();
        List<Category__c> categories = ProposalController.getCategories();
        List<Product__c> matchingProducts = ProposalController.searchProducts(
            category.Id,
            MOBILE_PHONE_SEARCH_TERM
        );
        List<Product__c> allProducts = ProposalController.searchProducts(
            null,
            null
        );
        List<Product__c> noMatches = ProposalController.searchProducts(
            category.Id,
            NO_MATCH_SEARCH_TERM
        );
        Test.stopTest();

        // Then
        Assert.areEqual(1, categories.size());
        Assert.areEqual(category.Name, categories[0].Name);
        Assert.areEqual(1, matchingProducts.size());
        Assert.areEqual(MOBILE_PHONE_PRODUCT, matchingProducts[0].Name);
        Assert.areEqual(3, allProducts.size());
        Assert.areEqual(0, noMatches.size());
    }

    @IsTest
    static void saveProposalUsesOpportunityDiscountAndCalculatesTotals() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY);
        Product__c product = getProduct(MOBILE_PHONE_PRODUCT);

        // When
        Test.startTest();
        ProposalController.saveProposal(
            new List<Proposal_Product__c>{
                makeProposalProduct(product.Id, 2)
            },
            opportunity.Id
        );
        Test.stopTest();

        // Then
        Proposal__c proposal = [
            SELECT
                Id,
                Name,
                Status__c,
                Proposal_Number__c,
                Total_Price__c,
                Total_Discount__c
            FROM Proposal__c
            WHERE Opportunity__c = :opportunity.Id
            LIMIT 1
        ];
        Proposal_Product__c proposalProduct = [
            SELECT
                Product__c,
                Quantity__c,
                Unit_Price__c,
                Applied_Discount__c,
                Price_after_Discount__c
            FROM Proposal_Product__c
            WHERE Proposal__c = :proposal.Id
            LIMIT 1
        ];

        Assert.areEqual(
            opportunity.Name + ' - [' + proposal.Proposal_Number__c + ']',
            proposal.Name
        );
        Assert.areEqual(DRAFT_STATUS, proposal.Status__c);
        Assert.areEqual(product.Id, proposalProduct.Product__c);
        Assert.areEqual(2, proposalProduct.Quantity__c);
        Assert.areEqual(100, proposalProduct.Unit_Price__c);
        Assert.areEqual(10, proposalProduct.Applied_Discount__c);
        Assert.areEqual(90, proposalProduct.Price_after_Discount__c);
        Assert.areEqual(180, proposal.Total_Price__c);
        Assert.areEqual(20, proposal.Total_Discount__c);
    }

    @IsTest
    static void saveProposalUsesOpportunityDiscountInsteadOfAccountDiscount() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY_WITH_DISCOUNT);
        Product__c product = getProduct(ACCESSORY_PRODUCT);

        // When
        Test.startTest();
        ProposalController.saveProposal(
            new List<Proposal_Product__c>{
                makeProposalProduct(product.Id, 1)
            },
            opportunity.Id
        );
        Test.stopTest();

        // Then
        Proposal_Product__c proposalProduct = [
            SELECT
                Quantity__c,
                Unit_Price__c,
                Applied_Discount__c,
                Price_after_Discount__c
            FROM Proposal_Product__c
            WHERE Product__c = :product.Id
            LIMIT 1
        ];

        Assert.areEqual(1, proposalProduct.Quantity__c);
        Assert.areEqual(19.99, proposalProduct.Unit_Price__c);
        Assert.areEqual(25, proposalProduct.Applied_Discount__c);
        Assert.areEqual(14.99, proposalProduct.Price_after_Discount__c);
    }

    @IsTest
    static void saveProposalUsesZeroWhenNoDiscountIsConfigured() {
        // Given
        Account account = new Account(Name = NO_DISCOUNT_ACCOUNT);
        insert account;
        Opportunity opportunity = makeOpportunity(
            NO_DISCOUNT_OPPORTUNITY,
            account.Id,
            null
        );
        insert opportunity;
        Product__c product = getProduct(MOBILE_PHONE_PRODUCT);

        // When
        Test.startTest();
        ProposalController.saveProposal(
            new List<Proposal_Product__c>{
                makeProposalProduct(product.Id, 1)
            },
            opportunity.Id
        );
        Test.stopTest();

        // Then
        Proposal_Product__c proposalProduct = [
            SELECT Applied_Discount__c, Price_after_Discount__c
            FROM Proposal_Product__c
            WHERE Proposal__r.Opportunity__c = :opportunity.Id
            LIMIT 1
        ];
        Assert.areEqual(0, proposalProduct.Applied_Discount__c);
        Assert.areEqual(100, proposalProduct.Price_after_Discount__c);
    }

    @IsTest
    static void saveProposalRejectsProductsWithoutABasePrice() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY);
        Product__c product = getProduct(MISSING_PRICE_PRODUCT);

        // When
        Test.startTest();
        Boolean wasBlocked = saveIsBlocked(
            new List<Proposal_Product__c>{
                makeProposalProduct(product.Id, 1)
            },
            opportunity.Id
        );
        Test.stopTest();

        // Then
        Assert.isTrue(
            wasBlocked,
            'Expected saveProposal to reject the proposal with products lacking a base price.'
        );
    }

    @IsTest
    static void saveProposalRejectsEmptyOrInvalidLines() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY);
        Product__c product = getProduct(MOBILE_PHONE_PRODUCT);

        // When
        Test.startTest();
        Boolean nullLinesBlocked = saveIsBlocked(null, opportunity.Id);
        Boolean emptyLinesBlocked = saveIsBlocked(
            new List<Proposal_Product__c>(),
            opportunity.Id
        );
        Boolean missingProductBlocked = saveIsBlocked(
            new List<Proposal_Product__c>{
                new Proposal_Product__c(Quantity__c = 1)
            },
            opportunity.Id
        );
        Boolean zeroQuantityBlocked = saveIsBlocked(
            new List<Proposal_Product__c>{
                makeProposalProduct(product.Id, 0)
            },
            opportunity.Id
        );
        Test.stopTest();

        // Then
        Assert.isTrue(nullLinesBlocked);
        Assert.isTrue(emptyLinesBlocked);
        Assert.isTrue(missingProductBlocked);
        Assert.isTrue(zeroQuantityBlocked);
    }

    @IsTest
    static void saveProposalRejectsDiscountOutsideTheAllowedRange() {
        // Given
        Account account = [
            SELECT Id
            FROM Account
            WHERE Name = :ACCOUNT
            LIMIT 1
        ];
        Opportunity tooLargeDiscount = makeOpportunity(
            HIGH_DISCOUNT_OPPORTUNITY,
            account.Id,
            101
        );
        Opportunity negativeDiscount = makeOpportunity(
            NEGATIVE_DISCOUNT_OPPORTUNITY,
            account.Id,
            -1
        );
        insert new List<Opportunity>{ tooLargeDiscount, negativeDiscount };
        
        Product__c product = getProduct(MOBILE_PHONE_PRODUCT);
        List<Proposal_Product__c> lines = new List<Proposal_Product__c>{
            makeProposalProduct(product.Id, 1)
        };

        // When
        Test.startTest();
        Boolean highDiscountBlocked = saveIsBlocked(lines, tooLargeDiscount.Id);
        Boolean negativeDiscountBlocked = saveIsBlocked(lines, negativeDiscount.Id);
        Test.stopTest();

        // Then
        Assert.isTrue(highDiscountBlocked);
        Assert.isTrue(negativeDiscountBlocked);
    }

    @IsTest
    static void sendAndDeleteAllowedOnlyOnDraftProposals() {
        // Given
        Opportunity opportunity = getOpportunity(OPPORTUNITY);
        Proposal__c draftProposalToSend = makeProposal(DRAFT_TO_SEND, opportunity.Id, DRAFT_STATUS, null, null);
        Proposal__c draftProposalToDelete = makeProposal(DRAFT_TO_DELETE, opportunity.Id, DRAFT_STATUS, null, null);
        Proposal__c sentProposal = makeProposal(ALREADY_SENT_PROPOSAL, opportunity.Id, SENT_STATUS, null, null);
        insert new List<Proposal__c>{
            draftProposalToSend,
            draftProposalToDelete,
            sentProposal
        };

        // When
        Test.startTest();
        ProposalController.sendProposal(draftProposalToSend.Id);
        ProposalController.deleteProposal(draftProposalToDelete.Id);
        Boolean sentProposalSendWasBlocked = sendIsBlocked(sentProposal.Id);
        Boolean sentProposalDeleteWasBlocked = deleteIsBlocked(sentProposal.Id);
        Boolean deletedProposalSendWasBlocked = sendIsBlocked(draftProposalToDelete.Id);
        Test.stopTest();

        // Then
        Assert.areEqual(
            SENT_STATUS,
            [SELECT Status__c FROM Proposal__c WHERE Id = :draftProposalToSend.Id]
            .Status__c
        );
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Proposal__c WHERE Id = :draftProposalToDelete.Id]
        );

        Assert.isTrue(sentProposalSendWasBlocked);
        Assert.isTrue(sentProposalDeleteWasBlocked);
        Assert.isTrue(deletedProposalSendWasBlocked);
    }

    /**********************
     *** HELPER METHODS ***
     **********************/

    // Helper methods to create test records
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

    private static Product__c makeProduct(
        String name,
        Id categoryId,
        Decimal basePrice
    ) {
        return new Product__c(
            Name = name,
            Category__c = categoryId,
            Base_Price__c = basePrice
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
        Id productId,
        Decimal quantity
    ) {
        return new Proposal_Product__c(
            Product__c = productId,
            Quantity__c = quantity
        );
    }

    // Helper methods to retrieve test data
    private static Opportunity getOpportunity(String name) {
        return [
            SELECT Id, Name
            FROM Opportunity
            WHERE Name = :name
            LIMIT 1
        ];
    }

    private static Category__c getCategory() {
        return [
            SELECT Id, Name
            FROM Category__c
            WHERE Name = :CATEGORY
            LIMIT 1
        ];
    }

    private static Product__c getProduct(String name) {
        return [
            SELECT Id
            FROM Product__c
            WHERE Name = :name
            LIMIT 1
        ];
    }

    // Helper methods to test for blocked actions
    private static Boolean saveIsBlocked(
        List<Proposal_Product__c> products,
        Id opportunityId
    ) {
        try {
            ProposalController.saveProposal(products, opportunityId);
            return false;
        } catch (AuraHandledException expectedError) {
            return true;
        }
    }

    private static Boolean sendIsBlocked(Id proposalId) {
        try {
            ProposalController.sendProposal(proposalId);
            return false;
        } catch (AuraHandledException expectedError) {
            return true;
        }
    }

    private static Boolean deleteIsBlocked(Id proposalId) {
        try {
            ProposalController.deleteProposal(proposalId);
            return false;
        } catch (AuraHandledException expectedError) {
            return true;
        }
    }
}
