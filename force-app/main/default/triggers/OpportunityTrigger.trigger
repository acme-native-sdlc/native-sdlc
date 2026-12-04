/**
 * @description Single trigger on Opportunity delegating all logic to OpportunityTriggerHandler.
 */
trigger OpportunityTrigger on Opportunity (before insert, before update) {
    new OpportunityTriggerHandler(Trigger.new, Trigger.oldMap).run(Trigger.operationType);
}
