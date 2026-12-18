public with sharing class ProposalTriggerHandler {
    
    public static void validateDraftStatusOnUpdate(
        List<Proposal__c> proposals,
        Map<Id, Proposal__c> oldProposalsById
    ) {
        for (Proposal__c proposal : proposals) {
            Proposal__c oldProposal = oldProposalsById.get(proposal.Id);
            addErrorIfNotDraft(proposal, oldProposal.Status__c);
        }
    }

    public static void validateDraftStatusOnDelete(List<Proposal__c> proposals) {
        for (Proposal__c proposal : proposals) {
            addErrorIfNotDraft(proposal, proposal.Status__c);
        }
    }

    private static void addErrorIfNotDraft(Proposal__c proposal, String status) {
        if (status != 'Draft') {
            proposal.addError(
                'Action blocked. Only Draft Proposals can be modified or deleted. ' +
                'This Proposal is currently in status: [' + status + '].'
            );
        }
    }
}
