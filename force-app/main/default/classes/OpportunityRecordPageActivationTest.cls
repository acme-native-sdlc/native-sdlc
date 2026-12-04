/**
 * @description Independent spec-driven unit tests for GitHub Spec Issue #3
 *              (Activate Opportunity_Record_Page as Org Default View Page for Opportunity).
 *              Covers positive access (AC-1/AC-2), negative validation, 200-record bulk
 *              create/update/read with governor-limit checks, and System.runAs CRUD/FLS
 *              security enforcement for unauthorized users.
 */
@IsTest
private class OpportunityRecordPageActivationTest {
    private static final String SALES_USER_ALIAS = 'rp3sale';
    private static final String APPROVER_USER_ALIAS = 'rp3appr';
    private static final String UNAUTHORIZED_USER_ALIAS = 'rp3unau';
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

        String uniqueSuffix = String.valueOf(DateTime.now().getTime()) + 'rp3';

        User salesUser = new User(
            FirstName = 'RecordPage',
            LastName = 'SalesRep',
            Alias = SALES_USER_ALIAS,
            Email = 'rp3.sales.' + uniqueSuffix + '@example.test',
            Username = 'rp3.sales.' + uniqueSuffix + '@example.test.native',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );

        User approverUser = new User(
            FirstName = 'RecordPage',
            LastName = 'Approver',
            Alias = APPROVER_USER_ALIAS,
            Email = 'rp3.approver.' + uniqueSuffix + '@example.test',
            Username = 'rp3.approver.' + uniqueSuffix + '@example.test.native',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );

        User unauthorizedUser = new User(
            FirstName = 'RecordPage',
            LastName = 'Unauthorized',
            Alias = UNAUTHORIZED_USER_ALIAS,
            Email = 'rp3.unauth.' + uniqueSuffix + '@example.test',
            Username = 'rp3.unauth.' + uniqueSuffix + '@example.test.native',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = standardProfile.Id
        );

        insert new List<User>{ salesUser, approverUser, unauthorizedUser };

        Map<String, Id> permSetByName = new Map<String, Id>();
        for (PermissionSet ps : [
            SELECT Id, Name
            FROM PermissionSet
            WHERE Name IN :new Set<String>{ PERMSET_SALES, PERMSET_APPROVER }
        ]) {
            permSetByName.put(ps.Name, ps.Id);
        }

        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(
                AssigneeId = salesUser.Id,
                PermissionSetId = permSetByName.get(PERMSET_SALES)
            ),
            new PermissionSetAssignment(
                AssigneeId = approverUser.Id,
                PermissionSetId = permSetByName.get(PERMSET_APPROVER)
            )
        };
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
            Amount = 50000,
            CloseDate = Date.today().addDays(30),
            Discount_Percent__c = discountPercent,
            Deal_Desk_Status__c = DealDeskService.STATUS_NOT_REQUIRED
        );
    }

    /**
     * @description AC-1 / AC-2 (Positive): Users with Deal_Desk_Sales_User or Deal_Desk_Approver
     *              can access Opportunity and all Opportunity_Record_Page / opportunityMarginBanner
     *              fields in USER_MODE without errors.
     */
    @IsTest
    static void testAuthorizedUsersCanReadAndEditRecordPageFields() {
        User salesUser = getTestUser(SALES_USER_ALIAS);
        User approverUser = getTestUser(APPROVER_USER_ALIAS);

        Test.startTest();
        System.runAs(salesUser) {
            Assert.isTrue(
                Schema.sObjectType.Opportunity.isAccessible(),
                'AC-1: Sales User must have read access to Opportunity.'
            );
            Assert.isTrue(
                Schema.sObjectType.Opportunity.fields.Discount_Percent__c.isAccessible(),
                'AC-1: Sales User must have read FLS on Discount_Percent__c.'
            );
            Assert.isTrue(
                Schema.sObjectType.Opportunity.fields.Deal_Desk_Status__c.isAccessible(),
                'AC-1: Sales User must have read FLS on Deal_Desk_Status__c.'
            );

            Opportunity salesOpp = buildOpportunity('RP3 Sales View Opp', 'Prospecting', 15);
            insert salesOpp;

            Opportunity queriedSalesOpp = [
                SELECT
                    Id,
                    Name,
                    AccountId,
                    Amount,
                    CloseDate,
                    StageName,
                    Discount_Percent__c,
                    Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :salesOpp.Id
                WITH USER_MODE
                LIMIT 1
            ];

            Assert.areEqual(
                15,
                queriedSalesOpp.Discount_Percent__c,
                'AC-1: Discount_Percent__c should be readable in USER_MODE for Deal_Desk_Sales_User.'
            );
            Assert.areEqual(
                DealDeskService.STATUS_NOT_REQUIRED,
                queriedSalesOpp.Deal_Desk_Status__c,
                'AC-1: Deal_Desk_Status__c should be readable in USER_MODE for Deal_Desk_Sales_User.'
            );
        }

        System.runAs(approverUser) {
            Assert.isTrue(
                Schema.sObjectType.Opportunity.fields.Discount_Percent__c.isAccessible() &&
                Schema.sObjectType.Opportunity.fields.Discount_Percent__c.isUpdateable(),
                'AC-1: Deal_Desk_Approver must have read/edit FLS on Discount_Percent__c.'
            );
            Assert.isTrue(
                Schema.sObjectType.Opportunity.fields.Deal_Desk_Status__c.isAccessible() &&
                Schema.sObjectType.Opportunity.fields.Deal_Desk_Status__c.isUpdateable(),
                'AC-1: Deal_Desk_Approver must have read/edit FLS on Deal_Desk_Status__c.'
            );

            Opportunity approverOpp = buildOpportunity('RP3 Approver View Opp', 'Negotiation/Review', 25);
            insert approverOpp;

            approverOpp.Deal_Desk_Status__c = DealDeskService.STATUS_APPROVED;
            update approverOpp;

            Opportunity queriedApproverOpp = [
                SELECT
                    Id,
                    Name,
                    Amount,
                    StageName,
                    Discount_Percent__c,
                    Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :approverOpp.Id
                WITH USER_MODE
                LIMIT 1
            ];

            Assert.areEqual(
                25,
                queriedApproverOpp.Discount_Percent__c,
                'AC-1: Approver should read 25% discount on Opportunity_Record_Page.'
            );
            Assert.areEqual(
                DealDeskService.STATUS_APPROVED,
                queriedApproverOpp.Deal_Desk_Status__c,
                'AC-1: Approver should read updated Approved Deal_Desk_Status__c in USER_MODE.'
            );
        }
        Test.stopTest();
    }

    /**
     * @description Security / Negative Case: User without Deal_Desk_Sales_User or
     *              Deal_Desk_Approver can access standard Opportunity fields (Org Default page)
     *              while standard CRUD/FLS restrictions block Deal Desk custom fields.
     */
    @IsTest
    static void testUnauthorizedUserEnforcesFlsOnDealDeskFields() {
        User salesUser = getTestUser(SALES_USER_ALIAS);
        User unauthorizedUser = getTestUser(UNAUTHORIZED_USER_ALIAS);

        Opportunity seededOpp;
        System.runAs(salesUser) {
            seededOpp = buildOpportunity('RP3 Security Opp', 'Qualification', 25);
            insert seededOpp;
        }

        Test.startTest();
        System.runAs(unauthorizedUser) {
            Assert.isTrue(
                Schema.sObjectType.Opportunity.isAccessible(),
                'Security: Unauthorized Standard User should still have standard Opportunity object read access for Org Default page.'
            );
            Assert.isFalse(
                Schema.sObjectType.Opportunity.fields.Discount_Percent__c.isAccessible(),
                'Security: Unauthorized user must NOT have read FLS on Discount_Percent__c.'
            );
            Assert.isFalse(
                Schema.sObjectType.Opportunity.fields.Discount_Percent__c.isUpdateable(),
                'Security: Unauthorized user must NOT have edit FLS on Discount_Percent__c.'
            );
            Assert.isFalse(
                Schema.sObjectType.Opportunity.fields.Deal_Desk_Status__c.isAccessible(),
                'Security: Unauthorized user must NOT have read FLS on Deal_Desk_Status__c.'
            );
            Assert.isFalse(
                Schema.sObjectType.Opportunity.fields.Deal_Desk_Status__c.isUpdateable(),
                'Security: Unauthorized user must NOT have edit FLS on Deal_Desk_Status__c.'
            );

            Boolean userModeQueryBlocked = false;
            try {
                List<Opportunity> restrictedQuery = [
                    SELECT Id, Name, Discount_Percent__c, Deal_Desk_Status__c
                    FROM Opportunity
                    WHERE Id = :seededOpp.Id
                    WITH USER_MODE
                ];
                Assert.isTrue(
                    restrictedQuery.isEmpty(),
                    'USER_MODE query with restricted Deal Desk fields must not return unrestricted rows.'
                );
            } catch (System.QueryException ex) {
                userModeQueryBlocked = true;
            }
            Assert.isTrue(
                userModeQueryBlocked,
                'Security: Querying Deal Desk fields WITH USER_MODE must throw QueryException for unauthorized user.'
            );

            List<Opportunity> rawOpps = [
                SELECT Id, Name, StageName, CloseDate, Discount_Percent__c, Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id = :seededOpp.Id
            ];
            SObjectAccessDecision decision = Security.stripInaccessible(AccessType.READABLE, rawOpps);
            Map<String, Set<String>> removedFields = decision.getRemovedFields();

            Assert.isTrue(
                removedFields.containsKey('Opportunity'),
                'Security: stripInaccessible must flag removed Opportunity fields for unauthorized user.'
            );
            Assert.isTrue(
                removedFields.get('Opportunity').contains('Discount_Percent__c'),
                'Security: Discount_Percent__c must be stripped for unauthorized user.'
            );
            Assert.isTrue(
                removedFields.get('Opportunity').contains('Deal_Desk_Status__c'),
                'Security: Deal_Desk_Status__c must be stripped for unauthorized user.'
            );
        }
        Test.stopTest();
    }

    /**
     * @description Negative / Regression Case: Activating Opportunity_Record_Page via
     *              Opportunity.object-meta.xml must not weaken Deal Desk validation rules.
     */
    @IsTest
    static void testNegativeClosedWonBlockedWithoutApproval() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            Opportunity opp = buildOpportunity('RP3 Negative Opp', 'Negotiation/Review', 28);
            insert opp;

            opp.StageName = DealDeskService.STAGE_CLOSED_WON;

            Test.startTest();
            Database.SaveResult result = Database.update(opp, false);
            Test.stopTest();

            Assert.isFalse(
                result.isSuccess(),
                'Negative: Unapproved >20% discount Opportunity must remain blocked from Closed Won.'
            );
            Assert.isTrue(
                result.getErrors()[0].getMessage().contains('Closed Won'),
                'Negative: Expected Closed Won restriction error message.'
            );
        }
    }

    /**
     * @description Edge Case / Bulk (200 records): Bulk creating and updating 200 Opportunity
     *              records and reading all Opportunity_Record_Page fields in USER_MODE completes
     *              cleanly with no Apex regressions and within governor limits.
     */
    @IsTest
    static void testBulkTwoHundredOpportunitiesCreateUpdateAndUserModeRead() {
        User salesUser = getTestUser(SALES_USER_ALIAS);

        System.runAs(salesUser) {
            List<Opportunity> bulkOpps = new List<Opportunity>();
            for (Integer i = 0; i < 200; i++) {
                Decimal discount = (i < 100)
                    ? Math.mod(i, 21)
                    : 21 + Math.mod(i, 15);
                Opportunity opp = buildOpportunity('RP3 Bulk Opp ' + i, 'Qualification', discount);
                opp.Amount = 10000 + i;
                bulkOpps.add(opp);
            }

            Test.startTest();
            insert bulkOpps;

            for (Opportunity opp : bulkOpps) {
                opp.Amount = opp.Amount + 500;
            }
            update bulkOpps;

            List<Opportunity> queriedOpps = [
                SELECT
                    Id,
                    Name,
                    AccountId,
                    Amount,
                    CloseDate,
                    StageName,
                    Discount_Percent__c,
                    Deal_Desk_Status__c
                FROM Opportunity
                WHERE Id IN :bulkOpps
                WITH USER_MODE
            ];
            Integer queriesUsed = Limits.getQueries();
            Integer dmlUsed = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(
                200,
                queriedOpps.size(),
                'Bulk: All 200 Opportunity records must be readable in USER_MODE.'
            );

            Integer pendingCount = 0;
            Integer notRequiredCount = 0;
            for (Opportunity opp : queriedOpps) {
                Assert.isTrue(
                    opp.Amount >= 10500,
                    'Bulk: Updated Amount must persist across all 200 Opportunities.'
                );
                if (opp.Discount_Percent__c > 20) {
                    Assert.areEqual(
                        DealDeskService.STATUS_PENDING_APPROVAL,
                        opp.Deal_Desk_Status__c,
                        'Bulk: Records with >20% discount must remain Pending Approval.'
                    );
                    pendingCount++;
                } else {
                    Assert.areEqual(
                        DealDeskService.STATUS_NOT_REQUIRED,
                        opp.Deal_Desk_Status__c,
                        'Bulk: Records with <=20% discount must remain Not Required.'
                    );
                    notRequiredCount++;
                }
            }

            Assert.areEqual(100, pendingCount, 'Bulk: Expected 100 Pending Approval records.');
            Assert.areEqual(100, notRequiredCount, 'Bulk: Expected 100 Not Required records.');
            Assert.isTrue(
                queriesUsed <= 2,
                'Bulk: Must not execute SOQL inside loops. Queries used: ' + queriesUsed
            );
            Assert.isTrue(
                dmlUsed <= 2,
                'Bulk: Must use at most 2 DML statements. DML used: ' + dmlUsed
            );
        }
    }
}
