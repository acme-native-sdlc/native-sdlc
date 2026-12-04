'use strict';

const lwcRecommended = require('@salesforce/eslint-config-lwc/recommended');

module.exports = [
    {
        ignores: ['node_modules/**', '.sf/**', '.sfdx/**', '.agents/**', 'coverage/**', 'reports/**', 'delta/**'],
    },
    ...lwcRecommended.map((config) => ({
        ...config,
        files: ['force-app/**/lwc/**/*.js'],
    })),
];
