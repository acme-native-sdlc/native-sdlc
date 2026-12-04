/* eslint-disable @lwc/lwc/no-unexpected-wire-adapter-usages */
import { createElement } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import OpportunityMarginBanner from 'c/opportunityMarginBanner';

const buildMockRecord = (discountPercent, dealDeskStatus = 'Not Required') => ({
    apiName: 'Opportunity',
    id: '006000000000001AAA',
    fields: {
        Discount_Percent__c: { value: discountPercent },
        Deal_Desk_Status__c: { value: dealDeskStatus }
    }
});

const flushPromises = () => Promise.resolve();

describe('c-opportunity-margin-banner', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    function mountComponent(recordId = '006000000000001AAA') {
        const element = createElement('c-opportunity-margin-banner', {
            is: OpportunityMarginBanner
        });
        element.recordId = recordId;
        document.body.appendChild(element);
        return element;
    }

    it('renders Green banner when Discount_Percent__c is 8% (AC-3)', async () => {
        const element = mountComponent();

        getRecord.emit(buildMockRecord(8, 'Not Required'));
        await flushPromises();

        const banner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const title = element.shadowRoot.querySelector('[data-testid="margin-title"]');
        const message = element.shadowRoot.querySelector('[data-testid="margin-message"]');
        const statusBadge = element.shadowRoot.querySelector('[data-testid="deal-desk-status"]');

        expect(banner).not.toBeNull();
        expect(banner.dataset.status).toBe('green');
        expect(banner.className).toContain('slds-theme_success');
        expect(title.textContent).toContain('Healthy Margin');
        expect(message.textContent).toContain('8%');
        expect(statusBadge).toBeNull();
    });

    it('renders Yellow banner when Discount_Percent__c is 15% (AC-3)', async () => {
        const element = mountComponent();

        getRecord.emit(buildMockRecord(15, 'Not Required'));
        await flushPromises();

        const banner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const title = element.shadowRoot.querySelector('[data-testid="margin-title"]');
        const message = element.shadowRoot.querySelector('[data-testid="margin-message"]');
        const statusBadge = element.shadowRoot.querySelector('[data-testid="deal-desk-status"]');

        expect(banner).not.toBeNull();
        expect(banner.dataset.status).toBe('yellow');
        expect(banner.className).toContain('slds-theme_warning');
        expect(title.textContent).toContain('Moderate Discount');
        expect(message.textContent).toContain('15%');
        expect(statusBadge).toBeNull();
    });

    it('renders Red banner with Deal_Desk_Status__c badge when Discount_Percent__c is 25% (AC-3)', async () => {
        const element = mountComponent();

        getRecord.emit(buildMockRecord(25, 'Pending Approval'));
        await flushPromises();

        const banner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const title = element.shadowRoot.querySelector('[data-testid="margin-title"]');
        const message = element.shadowRoot.querySelector('[data-testid="margin-message"]');
        const statusBadge = element.shadowRoot.querySelector('[data-testid="deal-desk-status"]');

        expect(banner).not.toBeNull();
        expect(banner.dataset.status).toBe('red');
        expect(banner.className).toContain('slds-theme_error');
        expect(title.textContent).toContain('Deal Desk Approval Required');
        expect(message.textContent).toContain('25%');
        expect(message.textContent).toContain('Pending Approval');
        expect(statusBadge).not.toBeNull();
        expect(statusBadge.textContent.trim()).toBe('Pending Approval');
    });

    it('enforces exact boundary thresholds at 10%, 20%, and 20.01%', async () => {
        const element = mountComponent();

        getRecord.emit(buildMockRecord(10, 'Not Required'));
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-testid="margin-banner"]').dataset.status).toBe('green');

        getRecord.emit(buildMockRecord(20, 'Not Required'));
        await flushPromises();
        expect(element.shadowRoot.querySelector('[data-testid="margin-banner"]').dataset.status).toBe('yellow');

        getRecord.emit(buildMockRecord(20.01, 'Approved'));
        await flushPromises();
        const redBanner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const statusBadge = element.shadowRoot.querySelector('[data-testid="deal-desk-status"]');
        expect(redBanner.dataset.status).toBe('red');
        expect(statusBadge.textContent.trim()).toBe('Approved');
    });

    it('defaults to 0% Green when Discount_Percent__c is null', async () => {
        const element = mountComponent();

        getRecord.emit(buildMockRecord(null, null));
        await flushPromises();

        const banner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const message = element.shadowRoot.querySelector('[data-testid="margin-message"]');
        expect(banner.dataset.status).toBe('green');
        expect(message.textContent).toContain('0%');
    });

    it('renders error alert when wire adapter emits an error', async () => {
        const element = mountComponent();

        getRecord.error({ message: 'Record access error' });
        await flushPromises();

        const banner = element.shadowRoot.querySelector('[data-testid="margin-banner"]');
        const errorBox = element.shadowRoot.querySelector('[data-testid="margin-error"]');
        expect(banner).toBeNull();
        expect(errorBox).not.toBeNull();
        expect(errorBox.textContent).toContain('Unable to load Opportunity margin details.');
    });
});
