// Local Apps Script integration checks. MailApp is mocked; no email is sent.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');

const sent = [];
const properties = new Map();
const context = {
  console: { error() {} },
  ContentService: {
    MimeType: { JSON: 'application/json' },
    createTextOutput(text) { return { text, setMimeType() { return this; } }; },
  },
  MailApp: {
    getRemainingDailyQuota: () => 1000,
    sendEmail: (email) => sent.push(email),
  },
  Utilities: {
    DigestAlgorithm: { SHA_256: 'sha256' },
    computeDigest: (_, text) => crypto.createHash('sha256').update(text).digest(),
    base64EncodeWebSafe: (bytes) => Buffer.from(bytes).toString('base64url'),
    formatDate: (_, __, format) => format === 'yyyyMMdd' ? '20261113' : '2026-11-13 12:00:00',
  },
  PropertiesService: { getScriptProperties: () => ({
    getProperty: (key) => properties.get(key) ?? null,
    setProperty: (key, value) => properties.set(key, value),
    deleteProperty: (key) => properties.delete(key),
    getProperties: () => Object.fromEntries(properties),
  }) },
  LockService: { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) },
};
vm.createContext(context);
vm.runInContext(fs.readFileSync(path.join(__dirname, '../Qoout_Apps_Script_Code.gs'), 'utf8'), context);

const valid = {
  installationId: 'local-test-installation-111',
  title: 'Reminder timing', message: 'Morning reminder appeared late on my phone.',
  appVersion: '1.4.81', versionCode: '111',
  deviceManufacturer: 'Xiaomi', deviceBrand: 'Redmi', deviceModel: 'Redmi Note 9S',
  androidVersion: 'Android 12 (API 31)', timezoneId: 'Africa/Cairo', locale: 'ar_EG', website: '',
};
function post(data) {
  return JSON.parse(context.doPost({ postData: { contents: JSON.stringify(data) } }).text);
}
assert.equal(post(valid).success, true);
assert.match(sent[0].body, /Xiaomi/);
assert.match(sent[0].body, /Redmi Note 9S/);
assert.match(sent[0].htmlBody, /Africa\/Cairo/);
assert.match(sent[0].body, /111/);

const unsafe = { ...valid, installationId: 'local-escape-installation', deviceManufacturer: '<Xiaomi&Co>' };
assert.equal(post(unsafe).success, true);
assert.match(sent[1].htmlBody, /&lt;Xiaomi&amp;Co&gt;/);
assert.doesNotMatch(sent[1].htmlBody, /<Xiaomi&Co>/);

const oldClient = { ...valid, installationId: 'local-old-installation' };
delete oldClient.deviceManufacturer;
delete oldClient.deviceBrand;
delete oldClient.timezoneId;
assert.equal(post(oldClient).success, true);
assert.match(sent[2].body, /غير معروف/);

const longMessage = 'ت'.repeat(24999) + '🌙';
assert.equal(post({ ...valid, message: longMessage }).success, true);
assert.ok(sent.at(-1).body.includes(longMessage));
assert.ok(sent.at(-1).htmlBody.includes(longMessage));

const beforeHoneypot = sent.length;
assert.equal(post({ ...valid, website: 'spam' }).success, true);
assert.equal(sent.length, beforeHoneypot);
assert.equal(post({ ...valid, message: 'short' }).success, false);

for (let i = 0; i < 10; i++) {
  assert.equal(post({ ...valid, installationId: 'local-rate-limit-installation' }).success, true);
}
assert.equal(post({ ...valid, installationId: 'local-rate-limit-installation' }).success, false);
console.log('Support script: device fields, HTML escaping, old clients, validation and daily rate limit passed. No email sent.');
