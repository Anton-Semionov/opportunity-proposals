trigger ProposalProductTrigger on Proposal_Product__c (
    before update,
    before delete,
    after insert,
    after update,
    after delete,
    after undelete
) {
    switch on Trigger.operationType {
        when BEFORE_UPDATE {
            ProposalProductTriggerHandler.validateDraftProposalOnUpdate(Trigger.new, Trigger.oldMap);
        }
        when BEFORE_DELETE {
            ProposalProductTriggerHandler.validateDraftProposalOnDelete(Trigger.old);
        }
        when AFTER_INSERT {
            ProposalProductTriggerHandler.recalculateDraftProposalTotals(Trigger.new);
        }
        when AFTER_UPDATE {
            ProposalProductTriggerHandler.recalculateDraftProposalTotals(Trigger.new);
        }
        when AFTER_DELETE {
            ProposalProductTriggerHandler.recalculateDraftProposalTotals(Trigger.old);
        }
        when AFTER_UNDELETE {
            ProposalProductTriggerHandler.recalculateDraftProposalTotals(Trigger.new);
        }
    }

}