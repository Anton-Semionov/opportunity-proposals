@IsTest
private class ProposalTriggerHandlerTest {
    private static final String ACCOUNT = 'Proposal Lock Test Account';
    private static final String OPPORTUNITY = 'Proposal Lock Test Opportunity';
    private static final String DRAFT_PROPOSAL_TO_UPDATE = 'Draft Proposal To Update';
    private static final String DRAFT_PROPOSAL_TO_DELETE = 'Draft Proposal To Delete';
    private static final String SENT_PROPOSAL = 'Sent Proposal';
    private static final String UPDATED_DRAFT_PROPOSAL = 'Updated Draft Proposal';
    private static final String TEST_USER_ALIAS = 'propLock';
    private static final String BYPASS_TEST_USER_ALIAS = 'propByp';
    private static final String BYPASS_PERMISSION_SET_API_NAME = 'Bypass_Proposal_Locking';
    private static final String BYPASS_TEST_OPPORTUNITY = 'Proposal Bypass Test Opportunity';
    private static final String SENT_PROPOSAL_TO_UPDATE = 'Sent Proposal To Update';
    private static final String SENT_PROPOSAL_TO_DELETE = 'Sent Proposal To Delete';
    private static final String UPDATED_SENT_PROPOSAL = 'Updated Sent Proposal';
    private static final String LOCK_ERROR = 'Only Draft Proposals can be modified or deleted';

    @testSetup
    static void createTestData() {
        // Given
        User testUser = createTestUser(TEST_USER_ALIAS);
        System.runAs(testUser) {
            Account account = new Account(Name = ACCOUNT);
            insert account;

            Opportunity opportunity = new Opportunity(
                Name = OPPORTUNITY,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                AccountId = account.Id
            );
            insert opportunity;

            insert new List<Proposal__c>{
                makeProposal(DRAFT_PROPOSAL_TO_UPDATE, opportunity.Id, 'Draft'),
                makeProposal(DRAFT_PROPOSAL_TO_DELETE, opportunity.Id, 'Draft'),
                makeProposal(SENT_PROPOSAL, opportunity.Id, 'Sent')
            };
        }
    }

    @IsTest
    static void allowsNonDraftUpdatesAndDeletesWithBypassPermission() {
        // Given
        User bypassUser = createTestUser(BYPASS_TEST_USER_ALIAS);
        List<PermissionSet> bypassPermissionSets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = :BYPASS_PERMISSION_SET_API_NAME
        ];
        Assert.areEqual(
            1,
            bypassPermissionSets.size(),
            'The Bypass_Proposal_Locking permission set must exist in the org before running this test.'
        );
        insert new PermissionSetAssignment(
            AssigneeId = bypassUser.Id,
            PermissionSetId = bypassPermissionSets[0].Id
        );

        System.runAs(bypassUser) {
            Account account = new Account(Name = 'Proposal Bypass Test Account');
            insert account;

            Opportunity opportunity = new Opportunity(
                Name = BYPASS_TEST_OPPORTUNITY,
                StageName = 'Prospecting',
                CloseDate = Date.today().addDays(30),
                AccountId = account.Id
            );
            insert opportunity;

            Proposal__c proposalToUpdate = makeProposal(SENT_PROPOSAL_TO_UPDATE, opportunity.Id, 'Sent');
            Proposal__c proposalToDelete = makeProposal(SENT_PROPOSAL_TO_DELETE, opportunity.Id, 'Sent');
            insert new List<Proposal__c>{ proposalToUpdate, proposalToDelete };

            // When
            Assert.isTrue(
                FeatureManagement.checkPermission('Bypass_Proposal_Locking'),
                'The test user should have the Proposal locking bypass permission.'
            );
            Test.startTest();
            update new Proposal__c(
                Id = proposalToUpdate.Id,
                Name = UPDATED_SENT_PROPOSAL
            );
            delete proposalToDelete;
            Test.stopTest();

            // Then
            Assert.areEqual(
                UPDATED_SENT_PROPOSAL,
                [SELECT Name FROM Proposal__c WHERE Id = :proposalToUpdate.Id].Name,
                'A user with the bypass permission should be able to update a non-Draft Proposal.'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Proposal__c WHERE Id = :proposalToDelete.Id],
                'A user with the bypass permission should be able to delete a non-Draft Proposal.'
            );
        }
    }

    @IsTest
    static void blocksUpdatesAndDeletesForNonDraftProposals() {
        // Given
        User testUser = getTestUser();
        Proposal__c sentProposal = getProposal(SENT_PROPOSAL);

        // When
        System.runAs(testUser) {
            Test.startTest();
            Database.SaveResult updateResult = Database.update(
                new Proposal__c(
                    Id = sentProposal.Id,
                    Name = 'Changed Sent Proposal'
                ),
                false
            );
            Database.DeleteResult deleteResult = Database.delete(
                sentProposal,
                false
            );
            Test.stopTest();

            // Then
            Assert.isFalse(updateResult.isSuccess());
            Assert.isTrue(
                updateResult.getErrors()[0]
                    .getMessage()
                    .contains(LOCK_ERROR)
            );
            Assert.isFalse(deleteResult.isSuccess());
            Assert.isTrue(
                deleteResult.getErrors()[0]
                    .getMessage()
                    .contains(LOCK_ERROR)
            );
        }
    }

    @IsTest
    static void allowsUpdatesAndDeletesForDraftProposals() {
        // Given
        User testUser = getTestUser();
        Proposal__c proposalToUpdate = getProposal(DRAFT_PROPOSAL_TO_UPDATE);
        Proposal__c proposalToDelete = getProposal(DRAFT_PROPOSAL_TO_DELETE);

        // When
        System.runAs(testUser) {
            Test.startTest();
            update new Proposal__c(
                Id = proposalToUpdate.Id,
                Name = UPDATED_DRAFT_PROPOSAL
            );
            delete proposalToDelete;
            Test.stopTest();
        }

        // Then
        Assert.areEqual(
            UPDATED_DRAFT_PROPOSAL,
            [SELECT Name FROM Proposal__c WHERE Id = :proposalToUpdate.Id].Name,
            'A draft proposal should be updatable.'
        );
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Proposal__c WHERE Id = :proposalToDelete.Id],
            'A draft proposal should be deletable.'
        );
    }

    /**********************
     *** HELPER METHODS ***
     **********************/

    // Helper method for creating proposals in tests
    private static Proposal__c makeProposal(
        String name,
        Id opportunityId,
        String status
    ) {
        return new Proposal__c(
            Name = name,
            Opportunity__c = opportunityId,
            Status__c = status
        );
    }

    // Helper methods to retrieve test data
    private static Proposal__c getProposal(String name) {
        return [
            SELECT Id
            FROM Proposal__c
            WHERE Name = :name
            LIMIT 1
        ];
    }

    private static User getTestUser() {
        return [
            SELECT Id
            FROM User
            WHERE Alias = :TEST_USER_ALIAS
            LIMIT 1
        ];
    }

    // Helper method to create a test user with the Standard User profile
    private static User createTestUser(String alias) {
        Profile standardProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];
        String uniqueSuffix = String.valueOf(DateTime.now().getTime());

        User testUser = new User(
            Alias = alias,
            Email = 'proposal.lock.' + uniqueSuffix + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Proposal Lock Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = standardProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = 'proposal.lock.' + uniqueSuffix + '@example.com'
        );
        insert testUser;
        return testUser;
    }
}
