trigger ProposalTrigger on Proposal__c (before update, before delete) {
    
    if (FeatureManagement.checkPermission('Bypass_Proposal_Locking')) {
        return;
    }

    switch on Trigger.operationType {
        when BEFORE_UPDATE {
            ProposalTriggerHandler.validateDraftStatusOnUpdate(Trigger.new, Trigger.oldMap);
        }
        when BEFORE_DELETE {
            ProposalTriggerHandler.validateDraftStatusOnDelete(Trigger.old);
        }
    }
}