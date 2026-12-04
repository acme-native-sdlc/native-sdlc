/**
 * @description Independent spec-driven unit tests for DealDeskService, OpportunityTriggerHandler,
 *              and OpportunityTrigger covering AC-1, AC-2, 200-record bulk processing,
 *              boundary conditions, and System.runAs Permission Set security enforcement.
 */
@IsTest
private class DealDeskServiceTest {
    private static final String SALES_USER_ALIAS = 'ddsales';
    private static final String APPROVER_USER_ALIAS = 'ddappr';
    private static final String PERMSET_SALES = 'Deal_Desk_Sales_User';
    private static final String PERMSET_APPROVER = 'Deal_Desk_Approver';

    @TestSetup
    static void setupTestUsers() {
        Profile standardProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];

        String uniqueSuffix = String.valueOf(DateTime.now().getTime());

        User salesUser = new User(
            FirstName = 'DealDesk',
            LastName = 'SalesRep',
            Alias = SALES_USER_ALIAS,
            Email = 'dd.sales.' + uniqueSuffix + '@example.test',
            Username = 'dd.sales.' + uniqueSuffix + '@example.test.native',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );

        User approverUser = new User(
            FirstName = 'DealDesk',
            LastName = 'Approver',
            Alias = APPROVER_USER_ALIAS,
            Email = 'dd.approver.' + uniqueSuffix + '@example.test',
            Username = 'dd.approver.' + uniqueSuffix + '@example.test.native',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );

        insert new List<User>{ salesUser, approverUser };

        Map<String, Id> permSetByName = new Map<String, Id>();
        for (PermissionSet ps : [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name IN :new Set<String>{ PERMSET_SALES, PERMSET_APPROVER }
        ]) {
            permSetByName.put(ps.Name, ps.Id);
        }

        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = salesUser.Id,
                PermissionSetId = permSetByName.get(PERMSET_SALES)
            ),
            new PermissionSetAssignment(
                AssigneeId = approverUser.Id,
                PermissionSetId = permSetByName.get(PERMSET_APPROVER)
            )
        };
        insert assignments;
    }

    private static User getTestUser(String alias) {
        return [
            SELECT Id, Alias
            FROM User
            WHERE Alias = :alias
            LIMIT 1
        ];
    }

    private static Opportunity buildOpportunity(
        String name,
        String stageName,
        Decimal discountPercent
    ) {
        return new Opportunity(
            Name = name,
            StageName = stageName,
            CloseDate = Date.today().addDays(30),
            Discount_Percent__c = discountPercent,
            Deal_Desk_Status__c = DealDeskService.STATUS_NOT_REQUIRED
        );
    }

    /**
     * @description AC-1: Opportunity with Discount_Percent__c = 25 and Deal_Desk_Status__c = 'Not Required'
     *              automatically transitions to 'Pending Approval' on insert and update.
     */
    @IsTest
    static void testAutoPendingApprovalWhenDiscountExceedsTwentyPercent() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Opportunity insertOpp = buildOpportunity('AC1 Insert Opp', 'Prospecting', 25);
            Opportunity updateOpp = buildOpportunity('AC1 Update Opp', 'Prospecting', 10);

            Test.startTest();
            insert new List<Opportunity>{ insertOpp, updateOpp };

            updateOpp.Discount_Percent__c = 25;
            update updateOpp;
            Test.stopTest();

            Map<Id, Opportunity> savedOpps = new Map<Id, Opportunity>([
                SELECT Id, Discount_Percent__c, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id IN :new Set<Id>{ insertOpp.Id, updateOpp.Id }
            ]);

            Assert.areEqual(
                DealDeskService.STATUS_PENDING_APPROVAL,
                savedOpps.get(insertOpp.Id).Deal_Desk_Status__c,
                'AC-1: Insert with 25% discount should automatically set Deal Desk Status to Pending Approval.'
            );
            Assert.areEqual(
                DealDeskService.STATUS_PENDING_APPROVAL,
                savedOpps.get(updateOpp.Id).Deal_Desk_Status__c,
                'AC-1: Update increasing discount to 25% should automatically set Deal Desk Status to Pending Approval.'
            );
        }
    }

    /**
     * @description AC-2 (Negative): Opportunity with 25% discount and Pending Approval cannot be moved
     *              to Closed Won until Deal Desk Status is Approved.
     */
    @IsTest
    static void testClosedWonBlockedWithoutApproval() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Opportunity opp = buildOpportunity('AC2 Blocked Close Opp', 'Negotiation/Review', 25);
            insert opp;

            opp.StageName = DealDeskService.STAGE_CLOSED_WON;

            Test.startTest();
            Database.SaveResult result = Database.update(opp, false);
            Test.stopTest();

            Assert.isFalse(
                result.isSuccess(),
                'AC-2: Setting StageName to Closed Won with 25% discount and Pending Approval must be blocked.'
            );
            Assert.areEqual(1, result.getErrors().size(), 'Expected exactly one validation error.');
            Assert.isTrue(
                result.getErrors()[0].getMessage().contains('Closed Won'),
                'Error message should clearly state Closed Won restriction. Actual: ' +
                result.getErrors()[0].getMessage()
            );
        }
    }

    /**
     * @description AC-2 (Positive): Deal_Desk_Approver can approve a 25% discount Opportunity
     *              and subsequently move it to Closed Won.
     */
    @IsTest
    static void testClosedWonSucceedsAfterApproverApproves() {
        User approverUser = getTestUser(APPROVER_USER_ALIAS);

        System.runAs(approverUser) {
            Opportunity opp = buildOpportunity('AC2 Approved Close Opp', 'Negotiation/Review', 25);
            insert opp;

            Opportunity inserted = [
                SELECT Id, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :opp.Id
            ];
            Assert.areEqual(
                DealDeskService.STATUS_PENDING_APPROVAL,
                inserted.Deal_Desk_Status__c,
                'Opportunity with 25% discount should start in Pending Approval.'
            );

            Test.startTest();
            opp.Deal_Desk_Status__c = DealDeskService.STATUS_APPROVED;
            update opp;

            opp.StageName = DealDeskService.STAGE_CLOSED_WON;
            update opp;
            Test.stopTest();

            Opportunity closedOpp = [
                SELECT Id, StageName, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :opp.Id
            ];
            Assert.areEqual(
                DealDeskService.STATUS_APPROVED,
                closedOpp.Deal_Desk_Status__c,
                'Deal Desk Status should remain Approved.'
            );
            Assert.areEqual(
                DealDeskService.STAGE_CLOSED_WON,
                closedOpp.StageName,
                'AC-2: Moving to Closed Won should succeed once Approved by Deal Desk Approver.'
            );
        }
    }

    /**
     * @description Approver can set Deal Desk Status to Rejected; status is preserved (not reset
     *              to Pending Approval) and Closed Won remains blocked.
     */
    @IsTest
    static void testApproverCanRejectAndRejectedBlocksClosedWon() {
        User approverUser = getTestUser(APPROVER_USER_ALIAS);

        System.runAs(approverUser) {
            Opportunity opp = buildOpportunity('Rejected Discount Opp', 'Negotiation/Review', 30);
            insert opp;

            Test.startTest();
            opp.Deal_Desk_Status__c = DealDeskService.STATUS_REJECTED;
            update opp;

            Opportunity rejectedOpp = [
                SELECT Id, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :opp.Id
            ];
            Assert.areEqual(
                DealDeskService.STATUS_REJECTED,
                rejectedOpp.Deal_Desk_Status__c,
                'Deal Desk Approver should be able to set status to Rejected without auto-reset to Pending Approval.'
            );

            opp.StageName = DealDeskService.STAGE_CLOSED_WON;
            Database.SaveResult closeResult = Database.update(opp, false);
            Test.stopTest();

            Assert.isFalse(
                closeResult.isSuccess(),
                'Rejected Opportunity with >20% discount must still be blocked from Closed Won.'
            );
        }
    }

    /**
     * @description Security / Negative Case: User without Deal_Desk_Approver Permission Set is blocked
     *              from setting Deal_Desk_Status__c to Approved or Rejected on both insert and update.
     */
    @IsTest
    static void testUnauthorizedUserBlockedFromApprovingOrRejecting() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Opportunity existingOpp = buildOpportunity('Security Test Opp', 'Negotiation/Review', 25);
            insert existingOpp;

            Test.startTest();
            // Attempt unauthorized update to Approved
            existingOpp.Deal_Desk_Status__c = DealDeskService.STATUS_APPROVED;
            Database.SaveResult approveUpdateResult = Database.update(existingOpp, false);

            // Attempt unauthorized update to Rejected
            existingOpp.Deal_Desk_Status__c = DealDeskService.STATUS_REJECTED;
            Database.SaveResult rejectUpdateResult = Database.update(existingOpp, false);

            // Attempt unauthorized insert directly as Approved
            Opportunity directApproveOpp = buildOpportunity('Direct Approve Attempt', 'Prospecting', 25);
            directApproveOpp.Deal_Desk_Status__c = DealDeskService.STATUS_APPROVED;
            Database.SaveResult approveInsertResult = Database.insert(directApproveOpp, false);

            // Attempt unauthorized insert directly as Rejected
            Opportunity directRejectOpp = buildOpportunity('Direct Reject Attempt', 'Prospecting', 25);
            directRejectOpp.Deal_Desk_Status__c = DealDeskService.STATUS_REJECTED;
            Database.SaveResult rejectInsertResult = Database.insert(directRejectOpp, false);
            Test.stopTest();

            Assert.isFalse(
                approveUpdateResult.isSuccess(),
                'Unauthorized user must be blocked from updating Deal Desk Status to Approved.'
            );
            Assert.isTrue(
                approveUpdateResult.getErrors()[0].getMessage().contains('permission'),
                'Expected authorization error message on Approved update.'
            );

            Assert.isFalse(
                rejectUpdateResult.isSuccess(),
                'Unauthorized user must be blocked from updating Deal Desk Status to Rejected.'
            );
            Assert.isTrue(
                rejectUpdateResult.getErrors()[0].getMessage().contains('permission'),
                'Expected authorization error message on Rejected update.'
            );

            Assert.isFalse(
                approveInsertResult.isSuccess(),
                'Unauthorized user must be blocked from inserting Opportunity with Approved status.'
            );
            Assert.isFalse(
                rejectInsertResult.isSuccess(),
                'Unauthorized user must be blocked from inserting Opportunity with Rejected status.'
            );
        }
    }

    /**
     * @description Boundary tests around 20% threshold (null, 0%, 20%, 20.01%).
     */
    @IsTest
    static void testDiscountThresholdBoundaries() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Opportunity nullDiscount = buildOpportunity('Null Discount', 'Closed Won', null);
            Opportunity zeroDiscount = buildOpportunity('Zero Discount', 'Closed Won', 0);
            Opportunity exactTwenty = buildOpportunity('Exact 20 Discount', 'Closed Won', 20);
            Opportunity justOverTwenty = buildOpportunity('Over 20 Discount', 'Prospecting', 20.01);

            Test.startTest();
            insert new List<Opportunity>{ nullDiscount, zeroDiscount, exactTwenty, justOverTwenty };
            Test.stopTest();

            Map<Id, Opportunity> results = new Map<Id, Opportunity>([
                SELECT Id, StageName, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id IN :new Set<Id>{ nullDiscount.Id, zeroDiscount.Id, exactTwenty.Id, justOverTwenty.Id }
            ]);

            Assert.areEqual(DealDeskService.STATUS_NOT_REQUIRED, results.get(nullDiscount.Id).Deal_Desk_Status__c);
            Assert.areEqual(DealDeskService.STAGE_CLOSED_WON, results.get(nullDiscount.Id).StageName);
            Assert.areEqual(DealDeskService.STATUS_NOT_REQUIRED, results.get(zeroDiscount.Id).Deal_Desk_Status__c);
            Assert.areEqual(DealDeskService.STATUS_NOT_REQUIRED, results.get(exactTwenty.Id).Deal_Desk_Status__c);
            Assert.areEqual(DealDeskService.STAGE_CLOSED_WON, results.get(exactTwenty.Id).StageName);
            Assert.areEqual(
                DealDeskService.STATUS_PENDING_APPROVAL,
                results.get(justOverTwenty.Id).Deal_Desk_Status__c,
                '20.01% discount must trigger Pending Approval.'
            );
        }
    }

    /**
     * @description Edge Case / Bulk (200 records): Bulk insert and update of 200 Opportunities with
     *              mixed Discount_Percent__c values (0%-35%) processes cleanly within governor limits.
     */
    @IsTest
    static void testBulkTwoHundredOpportunitiesMixedDiscounts() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            List<Opportunity> bulkOpps = new List<Opportunity>();
            // 200 records: 100 with <= 20% (0..20), 100 with > 20% (21..35)
            for (Integer i = 0; i < 200; i++) {
                Decimal discount = (i < 100)
                    ? Math.mod(i, 21) // 0% to 20%
                    : 21 + Math.mod(i, 15); // 21% to 35%
                bulkOpps.add(buildOpportunity('Bulk Opp ' + i, 'Qualification', discount));
            }

            Test.startTest();
            insert bulkOpps;

            List<Opportunity> insertedOpps = [
                SELECT Id, Discount_Percent__c, Deal_Desk_Status__c, StageName
                FROM Opportunity
                WHERE Id IN :bulkOpps
            ];

            Integer pendingCount = 0;
            Integer notRequiredCount = 0;
            for (Opportunity opp : insertedOpps) {
                if (opp.Discount_Percent__c > 20) {
                    Assert.areEqual(
                        DealDeskService.STATUS_PENDING_APPROVAL,
                        opp.Deal_Desk_Status__c,
                        'Bulk record >20% must transition to Pending Approval.'
                    );
                    pendingCount++;
                } else {
                    Assert.areEqual(
                        DealDeskService.STATUS_NOT_REQUIRED,
                        opp.Deal_Desk_Status__c,
                        'Bulk record <=20% must remain Not Required.'
                    );
                    notRequiredCount++;
                }
                opp.StageName = DealDeskService.STAGE_CLOSED_WON;
            }

            List<Database.SaveResult> updateResults = Database.update(insertedOpps, false);
            Integer queriesUsed = Limits.getQueries();
            Integer dmlUsed = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(100, pendingCount, 'Expected 100 Opportunities >20% in Pending Approval.');
            Assert.areEqual(100, notRequiredCount, 'Expected 100 Opportunities <=20% in Not Required.');

            Integer successCount = 0;
            Integer blockedCount = 0;
            for (Integer i = 0; i < updateResults.size(); i++) {
                if (insertedOpps[i].Discount_Percent__c > 20) {
                    Assert.isFalse(
                        updateResults[i].isSuccess(),
                        'Unapproved >20% Opportunity must fail Closed Won transition in bulk update.'
                    );
                    blockedCount++;
                } else {
                    Assert.isTrue(
                        updateResults[i].isSuccess(),
                        'Opportunity <=20% must succeed Closed Won transition in bulk update.'
                    );
                    successCount++;
                }
            }

            Assert.areEqual(100, successCount, 'All 100 <=20% Opportunities should close cleanly.');
            Assert.areEqual(100, blockedCount, 'All 100 >20% unapproved Opportunities should be blocked cleanly.');
            Assert.isTrue(queriesUsed <= 1, 'Trigger logic must not execute SOQL inside loops. Queries used: ' + queriesUsed);
            Assert.isTrue(dmlUsed <= 2, 'Bulk test should use at most 2 DML statements. DML used: ' + dmlUsed);
        }
    }

    /**
     * @description Defensive guard check for empty/null input collections passed directly to DealDeskService.
     */
    @IsTest
    static void testProcessBeforeSaveHandlesNullAndEmptyLists() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Test.startTest();
            DealDeskService.processBeforeSave(null, null);
            DealDeskService.processBeforeSave(new List<Opportunity>(), new Map<Id, Opportunity>());
            Integer dmlUsed = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(0, dmlUsed, 'Null/empty calls should execute zero DML.');
        }
    }
}
