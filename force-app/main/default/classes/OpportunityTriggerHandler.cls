/**
 * @description Trigger handler for OpportunityTrigger. Delegates business logic to domain services.
 */
public with sharing class OpportunityTriggerHandler {
    private final List<Opportunity> newRecords;
    private final Map<Id, Opportunity> oldRecordsMap;

    /**
     * @description Constructs the handler with trigger context collections.
     * @param newRecords Incoming records from Trigger.new
     * @param oldRecordsMap Prior records from Trigger.oldMap (null for insert)
     */
    public OpportunityTriggerHandler(
        List<Opportunity> newRecords,
        Map<Id, Opportunity> oldRecordsMap
    ) {
        this.newRecords = newRecords;
        this.oldRecordsMap = oldRecordsMap;
    }

    /**
     * @description Dispatches execution based on the current trigger operation type.
     * @param operationType Trigger.operationType value
     */
    public void run(System.TriggerOperation operationType) {
        if (operationType == System.TriggerOperation.BEFORE_INSERT) {
            beforeInsert();
        } else if (operationType == System.TriggerOperation.BEFORE_UPDATE) {
            beforeUpdate();
        }
    }

    /**
     * @description Handles before insert trigger execution.
     */
    public void beforeInsert() {
        DealDeskService.processBeforeSave(this.newRecords, null);
    }

    /**
     * @description Handles before update trigger execution.
     */
    public void beforeUpdate() {
        DealDeskService.processBeforeSave(this.newRecords, this.oldRecordsMap);
    }
}
