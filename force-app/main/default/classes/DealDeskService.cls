/**
 * @description Service class enforcing Deal Desk discount approval rules on Opportunities.
 *              Runs in bulkified trigger contexts with sharing enforced.
 */
public with sharing class DealDeskService {
    public static final Decimal DISCOUNT_APPROVAL_THRESHOLD = 20;
    public static final String STATUS_NOT_REQUIRED = 'Not Required';
    public static final String STATUS_PENDING_APPROVAL = 'Pending Approval';
    public static final String STATUS_APPROVED = 'Approved';
    public static final String STATUS_REJECTED = 'Rejected';
    public static final String STAGE_CLOSED_WON = 'Closed Won';
    public static final String APPROVER_CUSTOM_PERMISSION = 'Approve_Deal_Desk_Discounts';

    public static final String ERR_UNAUTHORIZED_STATUS_CHANGE =
        'You do not have permission to set Deal Desk Status to Approved or Rejected. ' +
        'Deal Desk Approver authorization is required.';
    public static final String ERR_APPROVAL_REQUIRED_FOR_CLOSED_WON =
        'Opportunities with a discount greater than 20% cannot be set to Closed Won ' +
        'until Deal Desk Status is Approved.';

    /**
     * @description Evaluates Opportunities in before insert / before update context:
     *              1. Blocks unauthorized transitions to Approved or Rejected.
     *              2. Automatically sets Deal_Desk_Status__c to Pending Approval when
     *                 Discount_Percent__c > 20 and status is neither Approved nor Rejected.
     *              3. Blocks StageName = Closed Won when Discount_Percent__c > 20 and
     *                 Deal_Desk_Status__c != Approved.
     * @param newOpportunities List of incoming Opportunity records from Trigger.new
     * @param oldOpportunityMap Map of prior Opportunity records from Trigger.oldMap (null on insert)
     */
    public static void processBeforeSave(
        List<Opportunity> newOpportunities,
        Map<Id, Opportunity> oldOpportunityMap
    ) {
        if (newOpportunities == null || newOpportunities.isEmpty()) {
            return;
        }

        Boolean hasApproverPermission = FeatureManagement.checkPermission(APPROVER_CUSTOM_PERMISSION);

        for (Opportunity opp : newOpportunities) {
            Opportunity oldOpp = (oldOpportunityMap != null && opp.Id != null)
                ? oldOpportunityMap.get(opp.Id)
                : null;

            validateApproverAuthorization(opp, oldOpp, hasApproverPermission);
            applyPendingApprovalStatus(opp);
            validateClosedWonEligibility(opp);
        }
    }

    private static void validateApproverAuthorization(
        Opportunity opp,
        Opportunity oldOpp,
        Boolean hasApproverPermission
    ) {
        String newStatus = opp.Deal_Desk_Status__c;
        Boolean isRestrictedStatus = (newStatus == STATUS_APPROVED || newStatus == STATUS_REJECTED);
        if (!isRestrictedStatus) {
            return;
        }

        Boolean statusChanged = (oldOpp == null || oldOpp.Deal_Desk_Status__c != newStatus);
        if (statusChanged && !hasApproverPermission) {
            opp.Deal_Desk_Status__c.addError(ERR_UNAUTHORIZED_STATUS_CHANGE);
        }
    }

    private static void applyPendingApprovalStatus(Opportunity opp) {
        if (!requiresDealDeskApproval(opp)) {
            return;
        }

        if (opp.Deal_Desk_Status__c != STATUS_APPROVED && opp.Deal_Desk_Status__c != STATUS_REJECTED) {
            opp.Deal_Desk_Status__c = STATUS_PENDING_APPROVAL;
        }
    }

    private static void validateClosedWonEligibility(Opportunity opp) {
        if (
            opp.StageName == STAGE_CLOSED_WON &&
            requiresDealDeskApproval(opp) &&
            opp.Deal_Desk_Status__c != STATUS_APPROVED
        ) {
            opp.StageName.addError(ERR_APPROVAL_REQUIRED_FOR_CLOSED_WON);
        }
    }

    private static Boolean requiresDealDeskApproval(Opportunity opp) {
        return opp.Discount_Percent__c != null && opp.Discount_Percent__c > DISCOUNT_APPROVAL_THRESHOLD;
    }
}
