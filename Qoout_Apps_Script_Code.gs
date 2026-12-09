/****************************************************
 * Qoout Support System - Google Apps Script
 * Centralized issue reporting through the app owner's Gmail
 * Daily limit: 10 reports per app installation (Africa/Cairo day)
 * Image formats: JPEG, PNG, WEBP, GIF, BMP, TIFF, HEIC, HEIF, AVIF
 ****************************************************/

const CONFIG = {
  EMAIL_TO: 'ahmed0elshafey0@gmail.com',
  SENDER_NAME: 'Qoout Support',
  SUBJECT: '[Qoout] بلاغ عن مشكلة',
  MAX_REPORTS_PER_DAY: 10,
  MAX_IMAGE_BYTES: 4 * 1024 * 1024,
  TIME_ZONE: 'Africa/Cairo'
};

function doGet() {
  return jsonResponse({
    success: true,
    service: 'Qoout Support',
    message: 'Qoout Support API is running.'
  });
}

function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      throw new Error('لم يتم إرسال بيانات البلاغ.');
    }

    const data = JSON.parse(e.postData.contents);

    // Honeypot anti-spam field. Genuine app requests keep it empty.
    if (data.website && String(data.website).trim() !== '') {
      return jsonResponse({ success: true });
    }

    const installationId = String(data.installationId || '').trim();
    if (
      installationId.length < 8 ||
      installationId.length > 100 ||
      !/^[a-zA-Z0-9._:-]+$/.test(installationId)
    ) {
      throw new Error('معرّف تثبيت التطبيق غير صالح.');
    }

    const message = cleanText(data.message, Infinity);
    if (message.length < 10) {
      throw new Error('يرجى كتابة تفاصيل المشكلة بشكل أوضح.');
    }

    const title = cleanText(data.title || 'بلاغ جديد', 150);
    checkDailyRateLimit(installationId);

    const appVersion = cleanText(data.appVersion || 'غير معروف', 50);
    const versionCode = cleanText(data.versionCode || 'غير معروف', 30);
    const deviceModel = cleanText(data.deviceModel || 'غير معروف', 100);
    const deviceManufacturer = cleanText(data.deviceManufacturer || 'غير معروف', 100);
    const deviceBrand = cleanText(data.deviceBrand || 'غير معروف', 100);
    const timezoneId = cleanText(data.timezoneId || 'غير معروف', 100);
    const androidVersion = cleanText(data.androidVersion || 'غير معروف', 100);
    const locale = cleanText(data.locale || 'غير معروف', 30);
    const receivedAt = Utilities.formatDate(
      new Date(),
      CONFIG.TIME_ZONE,
      'yyyy-MM-dd HH:mm:ss'
    );

    const attachments = [];
    if (data.imageBase64) {
      attachments.push(prepareImage(data));
    }

    const emailBody =
      'بلاغ جديد من تطبيق قُوت - Qoout\n\n' +
      'عنوان المشكلة:\n' + title + '\n\n' +
      'تفاصيل المشكلة:\n' + message + '\n\n' +
      '--------------------------------\n' +
      'معلومات التطبيق والجهاز\n' +
      '--------------------------------\n' +
      'التطبيق: Qoout\n' +
      'الإصدار: ' + appVersion + '\n' +
      'رقم الإصدار: ' + versionCode + '\n' +
      'موديل الهاتف: ' + deviceModel + '\n' +
      'الشركة المصنعة: ' + deviceManufacturer + '\n' +
      'العلامة التجارية: ' + deviceBrand + '\n' +
      'المنطقة الزمنية: ' + timezoneId + '\n' +
      'إصدار النظام: ' + androidVersion + '\n' +
      'لغة التطبيق: ' + locale + '\n' +
      'وقت الاستلام: ' + receivedAt + '\n\n' +
      'تم إرسال هذا البلاغ من نظام الدعم داخل تطبيق قُوت.';

    const htmlBody = `
      <div dir="rtl" style="font-family:Arial,sans-serif;color:#26352D;line-height:1.9;max-width:650px;margin:auto">
        <div style="background:#00311E;color:#fff;padding:18px;border-radius:10px 10px 0 0">
          <h2 style="margin:0">قُوت | Qoout</h2>
          <p style="margin:5px 0 0">نظام الإبلاغ عن المشكلات</p>
        </div>
        <div style="padding:20px;border:1px solid #ddd;border-radius:0 0 10px 10px">
          <h3>عنوان المشكلة</h3>
          <p>${escapeHtml(title)}</p>
          <h3>تفاصيل المشكلة</h3>
          <div style="background:#f5f7f5;padding:15px;border-radius:8px;white-space:pre-wrap">${escapeHtml(message)}</div>
          <h3>معلومات التطبيق والجهاز</h3>
          <table style="width:100%;border-collapse:collapse">
            <tr><td>الإصدار</td><td>${escapeHtml(appVersion)}</td></tr>
            <tr><td>رقم الإصدار</td><td>${escapeHtml(versionCode)}</td></tr>
            <tr><td>موديل الهاتف</td><td>${escapeHtml(deviceModel)}</td></tr>
            <tr><td>الشركة المصنعة</td><td>${escapeHtml(deviceManufacturer)}</td></tr>
            <tr><td>العلامة التجارية</td><td>${escapeHtml(deviceBrand)}</td></tr>
            <tr><td>المنطقة الزمنية</td><td>${escapeHtml(timezoneId)}</td></tr>
            <tr><td>إصدار النظام</td><td>${escapeHtml(androidVersion)}</td></tr>
            <tr><td>لغة التطبيق</td><td>${escapeHtml(locale)}</td></tr>
            <tr><td>وقت الاستلام</td><td>${escapeHtml(receivedAt)}</td></tr>
          </table>
          <hr>
          <p style="color:#166A45;font-weight:bold">هذا البلاغ تم إرساله من داخل تطبيق قُوت.</p>
        </div>
      </div>`;

    if (MailApp.getRemainingDailyQuota() < 1) {
      throw new Error('تم الوصول إلى الحد اليومي لإرسال البريد. يرجى المحاولة لاحقًا.');
    }

    MailApp.sendEmail({
      to: CONFIG.EMAIL_TO,
      subject: CONFIG.SUBJECT,
      body: emailBody,
      htmlBody: htmlBody,
      name: CONFIG.SENDER_NAME,
      attachments: attachments
    });

    return jsonResponse({ success: true, message: 'تم إرسال البلاغ بنجاح.' });

  } catch (error) {
    console.error(error);
    return jsonResponse({
      success: false,
      message: error && error.message ? error.message : 'حدث خطأ أثناء إرسال البلاغ.'
    });
  }
}

/**
 * 10 reports per Cairo calendar day for each app installation.
 * Uses Script Properties (not CacheService) so the daily count does not
 * expire after a few hours. The counter resets automatically at Cairo midnight.
 */
function checkDailyRateLimit(installationId) {
  const digest = Utilities.computeDigest(
    Utilities.DigestAlgorithm.SHA_256,
    installationId
  );
  const hash = Utilities.base64EncodeWebSafe(digest).replace(/=+$/, '');
  const dateKey = Utilities.formatDate(new Date(), CONFIG.TIME_ZONE, 'yyyyMMdd');
  const propertyKey = 'qoout_report_' + dateKey + '_' + hash;
  const cleanupMarker = 'qoout_rate_limit_cleanup_date';
  const props = PropertiesService.getScriptProperties();
  const lock = LockService.getScriptLock();

  lock.waitLock(10000);
  try {
    // Remove counters from previous days once, on the first request of a new day.
    if (props.getProperty(cleanupMarker) !== dateKey) {
      const all = props.getProperties();
      Object.keys(all).forEach(function (key) {
        if (key.indexOf('qoout_report_') === 0 && key !== propertyKey) {
          props.deleteProperty(key);
        }
      });
      props.setProperty(cleanupMarker, dateKey);
    }

    const current = Number(props.getProperty(propertyKey) || 0);
    if (current >= CONFIG.MAX_REPORTS_PER_DAY) {
      throw new Error('وصلت إلى الحد المسموح: 10 بلاغات يوميًا من هذا الجهاز. حاول غدًا.');
    }

    props.setProperty(propertyKey, String(current + 1));
  } finally {
    lock.releaseLock();
  }
}

function prepareImage(data) {
  let base64 = String(data.imageBase64 || '').trim();
  let mimeType = String(data.imageMimeType || '').toLowerCase().trim();

  const dataUrlMatch = base64.match(/^data:(image\/[a-z0-9.+-]+);base64,/i);
  if (dataUrlMatch) {
    if (!mimeType) mimeType = dataUrlMatch[1].toLowerCase();
    base64 = base64.substring(dataUrlMatch[0].length);
  }

  const mimeByExtension = {
    jpg: 'image/jpeg', jpeg: 'image/jpeg', jpe: 'image/jpeg',
    png: 'image/png', webp: 'image/webp', gif: 'image/gif',
    bmp: 'image/bmp', dib: 'image/bmp', tif: 'image/tiff',
    tiff: 'image/tiff', heic: 'image/heic', heif: 'image/heif',
    avif: 'image/avif'
  };
  const fileNameInput = String(data.imageName || 'qoout_report');
  const extensionMatch = fileNameInput.toLowerCase().match(/\.([a-z0-9]+)$/);
  if (!mimeType && extensionMatch) {
    mimeType = mimeByExtension[extensionMatch[1]] || '';
  }
  if (mimeType === 'image/jpg' || mimeType === 'image/pjpeg') mimeType = 'image/jpeg';

  const allowedTypes = [
    'image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/bmp',
    'image/tiff', 'image/heic', 'image/heif', 'image/avif'
  ];
  if (allowedTypes.indexOf(mimeType) === -1) {
    throw new Error('صيغة الصورة غير مدعومة. اختر JPG أو PNG أو WEBP أو GIF أو BMP أو TIFF أو HEIC أو AVIF.');
  }

  base64 = base64.replace(/\s/g, '');
  if (!base64 || !/^[A-Za-z0-9+/]*={0,2}$/.test(base64) || base64.length % 4 !== 0) {
    throw new Error('ملف الصورة غير صالح.');
  }

  const estimatedBytes = Math.floor(base64.length * 3 / 4);
  if (estimatedBytes > CONFIG.MAX_IMAGE_BYTES + 2) {
    throw new Error('حجم الصورة أكبر من 4 ميجابايت.');
  }

  const bytes = Utilities.base64Decode(base64);
  if (!bytes.length || bytes.length > CONFIG.MAX_IMAGE_BYTES) {
    throw new Error('حجم الصورة غير صالح.');
  }
  if (!matchesImageSignature(bytes, mimeType)) {
    throw new Error('محتوى الملف لا يتوافق مع صيغة الصورة المحددة.');
  }

  const extensionByMime = {
    'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp',
    'image/gif': 'gif', 'image/bmp': 'bmp', 'image/tiff': 'tiff',
    'image/heic': 'heic', 'image/heif': 'heif', 'image/avif': 'avif'
  };
  let safeName = fileNameInput.replace(/[^a-zA-Z0-9._-]/g, '_').substring(0, 60);
  safeName = safeName.replace(/\.[^.]+$/, '') || 'qoout_report';

  return Utilities.newBlob(
    bytes,
    mimeType,
    safeName + '.' + extensionByMime[mimeType]
  );
}

function matchesImageSignature(bytes, mimeType) {
  const b = bytes.map(function (value) { return value & 255; });
  const ascii = function (start, length) {
    return String.fromCharCode.apply(null, b.slice(start, start + length));
  };

  if (mimeType === 'image/jpeg') {
    return b.length >= 3 && b[0] === 255 && b[1] === 216 && b[2] === 255;
  }
  if (mimeType === 'image/png') {
    return b.length >= 8 && b[0] === 137 && ascii(1, 3) === 'PNG' && b[4] === 13 && b[5] === 10 && b[6] === 26 && b[7] === 10;
  }
  if (mimeType === 'image/webp') {
    return b.length >= 12 && ascii(0, 4) === 'RIFF' && ascii(8, 4) === 'WEBP';
  }
  if (mimeType === 'image/gif') {
    return b.length >= 6 && (ascii(0, 6) === 'GIF87a' || ascii(0, 6) === 'GIF89a');
  }
  if (mimeType === 'image/bmp') {
    return b.length >= 2 && ascii(0, 2) === 'BM';
  }
  if (mimeType === 'image/tiff') {
    return b.length >= 4 && (
      (b[0] === 0x49 && b[1] === 0x49 && b[2] === 0x2A && b[3] === 0x00) ||
      (b[0] === 0x4D && b[1] === 0x4D && b[2] === 0x00 && b[3] === 0x2A)
    );
  }
  if (mimeType === 'image/heic' || mimeType === 'image/heif' || mimeType === 'image/avif') {
    if (b.length < 12 || ascii(4, 4) !== 'ftyp') return false;
    const brand = ascii(8, 4);
    if (mimeType === 'image/avif') return brand === 'avif' || brand === 'avis';
    return ['heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'].indexOf(brand) !== -1;
  }
  return false;
}

function cleanText(value, maxLength) {
  return String(value || '')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '')
    .trim()
    .substring(0, maxLength);
}

function escapeHtml(value) {
  return String(value || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

function jsonResponse(data) {
  return ContentService
    .createTextOutput(JSON.stringify(data))
    .setMimeType(ContentService.MimeType.JSON);
}

function testEmail() {
  MailApp.sendEmail({
    to: CONFIG.EMAIL_TO,
    subject: '[Qoout] اختبار نظام البلاغات',
    body: 'تم تحديث نظام البلاغات في تطبيق قُوت بنجاح.',
    name: CONFIG.SENDER_NAME
  });
  Logger.log('Test email sent successfully.');
}
