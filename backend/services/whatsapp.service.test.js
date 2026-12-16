'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { test } = require('node:test');

const {
  WhatsAppDeliveryError,
  buildAttendanceNotification,
  normalizeWhatsAppPhone,
  sendAttendanceTemplate,
  verifyWebhookSignature,
} = require('./whatsapp.service');

const env = {
  WHATSAPP_ACCESS_TOKEN: 'unit-token-abc',
  WHATSAPP_PHONE_NUMBER_ID: '123456789012345',
  WHATSAPP_API_VERSION: 'v27.0',
  WHATSAPP_TEMPLATE_NAME: 'student_attendance_notice',
  WHATSAPP_TEMPLATE_LANGUAGE: 'id',
};

test('normalizes Indonesian guardian numbers and rejects invalid values', () => {
  assert.equal(normalizeWhatsAppPhone('0812 3456-7890'), '+6281234567890');
  assert.equal(normalizeWhatsAppPhone('+6281234567890'), '+6281234567890');
  assert.equal(normalizeWhatsAppPhone('invalid'), null);
});

test('builds a utility-template payload from database attendance values', () => {
  const notification = buildAttendanceNotification({
    studentName: 'Siswa Uji',
    nis: '00123',
    className: 'XI Hotel 1',
    majorName: 'Hotel',
    date: '2026-12-14',
    time: '07:41:12',
    status: 'Terlambat',
  });

  assert.deepEqual(notification.parameters, [
    'Siswa Uji',
    '00123',
    'XI Hotel 1',
    'Hotel',
    'TERLAMBAT',
    '14/12/2026',
    '07:41:12',
  ]);
  assert.match(notification.message, /Status: TERLAMBAT/);
});

test('sends an approved WhatsApp template through Meta Cloud API', async () => {
  let requestUrl;
  let requestOptions;
  const result = await sendAttendanceTemplate({
    phoneNumber: '081234567890',
    parameters: ['Nama', '001', 'X Hotel', 'Hotel', 'HADIR', '14/12/2026', '07:00:00'],
    env,
    fetchImpl: async (url, options) => {
      requestUrl = url;
      requestOptions = options;
      return {
        ok: true,
        status: 200,
        json: async () => ({ messages: [{ id: 'wamid.test-123' }] }),
      };
    },
  });
  const payload = JSON.parse(requestOptions.body);

  assert.equal(
    requestUrl,
    'https://graph.facebook.com/v27.0/123456789012345/messages',
  );
  assert.equal(requestOptions.headers.Authorization, 'Bearer unit-token-abc');
  assert.equal(payload.messaging_product, 'whatsapp');
  assert.equal(payload.type, 'template');
  assert.equal(payload.to, '6281234567890');
  assert.equal(payload.template.name, 'student_attendance_notice');
  assert.equal(payload.template.components[0].parameters.length, 7);
  assert.equal(Object.hasOwn(payload, 'biz_opaque_callback_data'), false);
  assert.equal(result.providerMessageId, 'wamid.test-123');
});

test('does not send with incomplete Cloud API configuration', async () => {
  await assert.rejects(
    sendAttendanceTemplate({
      phoneNumber: '081234567890',
      parameters: ['a', 'b', 'c', 'd', 'e', 'f', 'g'],
      env: {},
      fetchImpl: async () => {
        throw new Error('fetch must not be called');
      },
    }),
    (error) => error instanceof WhatsAppDeliveryError &&
      error.code === 'PROVIDER_NOT_CONFIGURED',
  );
});

test('classifies Meta rejection without exposing its response body', async () => {
  await assert.rejects(
    sendAttendanceTemplate({
      phoneNumber: '081234567890',
      parameters: ['a', 'b', 'c', 'd', 'e', 'f', 'g'],
      env,
      fetchImpl: async () => ({
        ok: false,
        status: 429,
        json: async () => ({
          error: { code: 4, message: 'Sensitive provider response' },
        }),
      }),
    }),
    (error) => error instanceof WhatsAppDeliveryError &&
      error.code === 'META_HTTP_429_CODE_4' &&
      error.outcome === 'rejected' &&
      error.retryable &&
      !error.message.includes('Sensitive provider response'),
  );
});

test('verifies Meta webhook signatures against the raw request body', () => {
  const secret = 'test-meta-app-secret';
  const rawBody = Buffer.from('{"object":"whatsapp_business_account"}');
  const signature = `sha256=${crypto
    .createHmac('sha256', secret)
    .update(rawBody)
    .digest('hex')}`;

  assert.equal(verifyWebhookSignature(rawBody, signature, secret), true);
  assert.equal(verifyWebhookSignature(rawBody, signature, 'wrong-secret'), false);
  assert.equal(verifyWebhookSignature(rawBody, '', secret), false);
});
