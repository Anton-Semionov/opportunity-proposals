trigger OpportunityTrigger on Opportunity(after update) {
    List<Opportunity> opportunitiesWithDiscountChanges = new List<Opportunity>();
    for (Opportunity opp : Trigger.new) {
        Opportunity oldOpp = Trigger.oldMap.get(opp.Id);
        if (opp.Discount__c != oldOpp.Discount__c) {
            opportunitiesWithDiscountChanges.add(opp);
        }
    }

    if (opportunitiesWithDiscountChanges.isEmpty()) {
        return;
    }

    OpportunityTriggerHandler.updateDraftProposalsOnDiscountChange(opportunitiesWithDiscountChanges);
}
