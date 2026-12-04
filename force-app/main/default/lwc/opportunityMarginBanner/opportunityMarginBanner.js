import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import DISCOUNT_PERCENT_FIELD from '@salesforce/schema/Opportunity.Discount_Percent__c';
import DEAL_DESK_STATUS_FIELD from '@salesforce/schema/Opportunity.Deal_Desk_Status__c';

const FIELDS = [DISCOUNT_PERCENT_FIELD, DEAL_DESK_STATUS_FIELD];
const GREEN_MAX_DISCOUNT = 10;
const YELLOW_MAX_DISCOUNT = 20;

export default class OpportunityMarginBanner extends LightningElement {
    @api recordId;

    record;
    error;

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredOpportunity({ data, error }) {
        if (data) {
            this.record = data;
            this.error = undefined;
        } else if (error) {
            this.error = error;
            this.record = undefined;
        }
    }

    get hasRecord() {
        return Boolean(this.record);
    }

    get hasError() {
        return Boolean(this.error);
    }

    get discountPercent() {
        const rawValue = getFieldValue(this.record, DISCOUNT_PERCENT_FIELD);
        return rawValue === null || rawValue === undefined ? 0 : Number(rawValue);
    }

    get formattedDiscount() {
        return `${this.discountPercent}%`;
    }

    get dealDeskStatus() {
        return getFieldValue(this.record, DEAL_DESK_STATUS_FIELD) || 'Not Required';
    }

    get marginLevel() {
        if (this.discountPercent > YELLOW_MAX_DISCOUNT) {
            return 'red';
        }
        if (this.discountPercent > GREEN_MAX_DISCOUNT) {
            return 'yellow';
        }
        return 'green';
    }

    get isRed() {
        return this.marginLevel === 'red';
    }

    get bannerClass() {
        const base = 'slds-notify slds-notify_alert slds-m-bottom_small banner-container';
        if (this.marginLevel === 'red') {
            return `${base} slds-theme_error`;
        }
        if (this.marginLevel === 'yellow') {
            return `${base} slds-theme_warning`;
        }
        return `${base} slds-theme_success`;
    }

    get iconName() {
        if (this.marginLevel === 'red') {
            return 'utility:error';
        }
        if (this.marginLevel === 'yellow') {
            return 'utility:warning';
        }
        return 'utility:success';
    }

    get iconVariant() {
        return this.marginLevel === 'yellow' ? '' : 'inverse';
    }

    get statusTitle() {
        if (this.marginLevel === 'red') {
            return 'Deal Desk Approval Required';
        }
        if (this.marginLevel === 'yellow') {
            return 'Moderate Discount — Monitor Margin';
        }
        return 'Healthy Margin';
    }

    get statusMessage() {
        if (this.marginLevel === 'red') {
            return `Discount (${this.formattedDiscount}) exceeds 20% and requires Deal Desk approval. Current Deal Desk Status: ${this.dealDeskStatus}.`;
        }
        if (this.marginLevel === 'yellow') {
            return `Discount (${this.formattedDiscount}) is between 10% and 20%. Review margin impact before closing.`;
        }
        return `Discount (${this.formattedDiscount}) is within standard margin guidelines (10% or less).`;
    }
}
