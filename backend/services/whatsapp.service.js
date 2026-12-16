'use strict';

const crypto = require('node:crypto');

const DEFAULT_API_VERSION = 'v27.0';
const DELIVERY_TIMEOUT_MS = 8000;

class WhatsAppDeliveryError extends Error {
  constructor(code, outcome, retryable = false) {
    super(code);
    this.name = 'WhatsAppDeliveryError';
    this.code = code;
    this.outcome = outcome;
    this.retryable = retryable;
  }
}

function normalizeWhatsAppPhone(value) {
  let phone = String(value || '').trim().replace(/[\s().-]/g, '');
  if (phone.startsWith('00')) {
    phone = `+${phone.slice(2)}`;
  } else if (phone.startsWith('0')) {
    phone = `+62${phone.slice(1)}`;
  } else if (phone.startsWith('62')) {
    phone = `+${phone}`;
  }

  if (!/^\+[1-9]\d{7,14}$/.test(phone)) {
    return null;
  }
  return phone;
}

function formatAttendanceDate(value) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(value || ''));
  return match ? `${match[3]}/${match[2]}/${match[1]}` : String(value || '');
}

function buildAttendanceNotification(data) {
  const parameters = [
    String(data.studentName || '').trim(),
    String(data.nis || '').trim(),
    String(data.className || '').trim(),
    String(data.majorName || '').trim(),
    data.status === 'Terlambat' ? 'TERLAMBAT' : 'HADIR',
    formatAttendanceDate(data.date),
    String(data.time || '').slice(0, 8),
  ];

  if (parameters.some((parameter) => !parameter)) {
    throw new Error('attendance notification data is incomplete');
  }

  const message = [
    'PEMBERITAHUAN KEHADIRAN SISWA',
    '',
    'Yth. Bapak/Ibu Orang Tua/Wali,',
    '',
    'Kami informasikan bahwa siswa berikut telah melakukan absensi:',
    '',
    `Nama Siswa: ${parameters[0]}`,
    `NIS: ${parameters[1]}`,
    `Kelas: ${parameters[2]}`,
    `Jurusan: ${parameters[3]}`,
    `Tanggal: ${parameters[5]}`,
    `Jam: ${parameters[6]}`,
    `Status: ${parameters[4]}`,
    '',
    'Terima kasih atas perhatian Bapak/Ibu.',
    '',
    'Sistem Absensi QR Siswa.',
  ].join('\n');

  return { parameters, message };
}

function getCloudApiConfig(env) {
  const accessToken = String(env.WHATSAPP_ACCESS_TOKEN || '').trim();
  const phoneNumberId = String(env.WHATSAPP_PHONE_NUMBER_ID || '').trim();
  const apiVersion = String(env.WHATSAPP_API_VERSION || DEFAULT_API_VERSION).trim();
  const templateName = String(env.WHATSAPP_TEMPLATE_NAME || '').trim();
  const templateLanguage = String(env.WHATSAPP_TEMPLATE_LANGUAGE || 'id').trim();

  if (!accessToken ||
      /^(replace|dummy|test|your[-_ ]?access[-_ ]?token)/i.test(accessToken) ||
      !/^\d+$/.test(phoneNumberId) ||
      !/^v\d{1,3}\.0$/.test(apiVersion) ||
      !/^[a-z0-9_]{1,512}$/.test(templateName) ||
      !/^[a-z]{2}(?:_[A-Z]{2})?$/.test(templateLanguage)) {
    throw new WhatsAppDeliveryError('PROVIDER_NOT_CONFIGURED', 'rejected');
  }

  return { accessToken, phoneNumberId, apiVersion, templateName, templateLanguage };
}

async function sendAttendanceTemplate({
  phoneNumber,
  parameters,
  env = process.env,
  fetchImpl = globalThis.fetch,
}) {
  const config = getCloudApiConfig(env);
  const normalizedPhone = normalizeWhatsAppPhone(phoneNumber);
  if (!normalizedPhone || !Array.isArray(parameters) || parameters.length !== 7) {
    throw new WhatsAppDeliveryError('INVALID_NOTIFICATION_DATA', 'rejected');
  }

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), DELIVERY_TIMEOUT_MS);
  let response;
  try {
    response = await fetchImpl(
      `https://graph.facebook.com/${config.apiVersion}/${config.phoneNumberId}/messages`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${config.accessToken}`,
          'Content-Type': 'application/json',
        },
        signal: controller.signal,
        body: JSON.stringify({
          messaging_product: 'whatsapp',
          recipient_type: 'individual',
          to: normalizedPhone.slice(1),
          type: 'template',
          template: {
            name: config.templateName,
            language: { code: config.templateLanguage },
            components: [{
              type: 'body',
              parameters: parameters.map((text) => ({
                type: 'text',
                text: String(text),
              })),
            }],
          },
        }),
      },
    );
  } catch (error) {
    const code = error.name === 'AbortError'
      ? 'DELIVERY_OUTCOME_UNKNOWN_TIMEOUT'
      : 'DELIVERY_OUTCOME_UNKNOWN_NETWORK';
    throw new WhatsAppDeliveryError(code, 'unknown');
  } finally {
    clearTimeout(timeout);
  }

  let payload = null;
  try {
    payload = await response.json();
  } catch (_) {
    payload = null;
  }
  if (!response.ok) {
    const providerCode = Number(payload?.error?.code);
    const suffix = Number.isSafeInteger(providerCode)
      ? `_CODE_${providerCode}`
      : '';
    const code = `META_HTTP_${response.status}${suffix}`;
    throw new WhatsAppDeliveryError(
      response.status >= 500 ? `DELIVERY_OUTCOME_UNKNOWN_HTTP_${response.status}` : code,
      response.status >= 500 ? 'unknown' : 'rejected',
      response.status === 429,
    );
  }

  const providerMessageId = payload?.messages?.[0]?.id;
  if (typeof providerMessageId !== 'string' || !providerMessageId.trim()) {
    throw new WhatsAppDeliveryError('DELIVERY_OUTCOME_UNKNOWN_RESPONSE', 'unknown');
  }
  return { providerMessageId: providerMessageId.trim() };
}

function verifyWebhookSignature(rawBody, signature, appSecret) {
  if (!Buffer.isBuffer(rawBody) || !signature || !appSecret) {
    return false;
  }
  const expected = `sha256=${crypto
    .createHmac('sha256', appSecret)
    .update(rawBody)
    .digest('hex')}`;
  const expectedBytes = Buffer.from(expected);
  const receivedBytes = Buffer.from(String(signature));
  return expectedBytes.length === receivedBytes.length &&
    crypto.timingSafeEqual(expectedBytes, receivedBytes);
}

module.exports = {
  WhatsAppDeliveryError,
  buildAttendanceNotification,
  normalizeWhatsAppPhone,
  sendAttendanceTemplate,
  verifyWebhookSignature,
};
