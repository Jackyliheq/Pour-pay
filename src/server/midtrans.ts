import { createHash, timingSafeEqual } from 'node:crypto';

interface MidtransNotification {
  order_id: string;
  status_code: string;
  gross_amount: string;
  signature_key: string;
}

interface MidtransChargeResponse {
  actions?: Array<{ name?: string; url?: string }>;
  expiry_time?: string;
}

interface MidtransStatusResponse {
  order_id: string;
  gross_amount: string;
  currency: string;
  transaction_status: string;
  fraud_status?: string;
}

function midtransConfiguration() {
  const serverKey = process.env.MIDTRANS_SERVER_KEY;
  const environment = process.env.MIDTRANS_ENV;
  if (!serverKey || environment !== 'sandbox') {
    throw new Error('Midtrans Sandbox configuration is missing or not set to sandbox.');
  }
  return {
    serverKey,
    baseUrl: 'https://api.sandbox.midtrans.com',
  };
}

function authorization(serverKey: string): string {
  return `Basic ${Buffer.from(`${serverKey}:`).toString('base64')}`;
}

export function verifyMidtransSignature(notification: MidtransNotification): boolean {
  const { serverKey } = midtransConfiguration();
  const expected = createHash('sha512')
    .update(`${notification.order_id}${notification.status_code}${notification.gross_amount}${serverKey}`)
    .digest();
  let received: Buffer;
  try {
    received = Buffer.from(notification.signature_key, 'hex');
  } catch {
    return false;
  }
  return received.length === expected.length && timingSafeEqual(received, expected);
}

export async function createMidtransQris(orderId: string, amount: number) {
  const { serverKey, baseUrl } = midtransConfiguration();
  const result = await fetch(`${baseUrl}/v2/charge`, {
    method: 'POST',
    headers: {
      authorization: authorization(serverKey),
      'content-type': 'application/json',
      accept: 'application/json',
    },
    body: JSON.stringify({
      payment_type: 'qris',
      transaction_details: { order_id: orderId, gross_amount: amount },
      qris: { acquirer: 'gopay' },
      custom_expiry: { expiry_duration: 15, unit: 'minute' },
    }),
    signal: AbortSignal.timeout(10_000),
  });
  const body = await result.json() as MidtransChargeResponse;
  if (!result.ok) {
    throw new Error(`Midtrans charge failed with HTTP ${result.status}.`);
  }
  const qrActionUrl = body.actions?.find((action) => action.name === 'generate-qr-code')?.url;
  if (!qrActionUrl || !qrActionUrl.startsWith('https://api.sandbox.midtrans.com/')) {
    throw new Error('Midtrans did not return a valid QR code URL.');
  }
  return { qrActionUrl, expiresAt: body.expiry_time ?? null };
}

export async function getMidtransStatus(orderId: string): Promise<MidtransStatusResponse> {
  const { serverKey, baseUrl } = midtransConfiguration();
  const result = await fetch(`${baseUrl}/v2/${encodeURIComponent(orderId)}/status`, {
    headers: { authorization: authorization(serverKey), accept: 'application/json' },
    signal: AbortSignal.timeout(10_000),
  });
  if (!result.ok) {
    throw new Error(`Midtrans status request failed with HTTP ${result.status}.`);
  }
  return await result.json() as MidtransStatusResponse;
}

export async function fetchMidtransQr(url: string) {
  const { serverKey, baseUrl } = midtransConfiguration();
  const parsedUrl = new URL(url);
  if (parsedUrl.origin !== baseUrl) {
    throw new Error('Midtrans QR URL is not on the Sandbox API host.');
  }
  const result = await fetch(parsedUrl, {
    headers: { authorization: authorization(serverKey), accept: 'image/png' },
    signal: AbortSignal.timeout(10_000),
  });
  if (!result.ok) {
    throw new Error(`Midtrans QR request failed with HTTP ${result.status}.`);
  }
  const contentType = result.headers.get('content-type') ?? '';
  if (!contentType.startsWith('image/')) {
    throw new Error('Midtrans did not return a QR image.');
  }
  const image = Buffer.from(await result.arrayBuffer());
  if (image.length > 2_000_000) {
    throw new Error('Midtrans QR image is unexpectedly large.');
  }
  return { image, contentType };
}

export async function cancelMidtransPayment(orderId: string) {
  const { serverKey, baseUrl } = midtransConfiguration();
  const result = await fetch(`${baseUrl}/v2/${encodeURIComponent(orderId)}/cancel`, {
    method: 'POST',
    headers: { authorization: authorization(serverKey), accept: 'application/json' },
    signal: AbortSignal.timeout(10_000),
  });
  if (!result.ok) {
    throw new Error(`Midtrans cancellation failed with HTTP ${result.status}.`);
  }
}
