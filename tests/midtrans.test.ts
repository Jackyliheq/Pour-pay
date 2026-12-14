import { createHash } from 'node:crypto';
import { afterEach, describe, expect, it } from 'vitest';
import { verifyMidtransSignature } from '../src/server/midtrans.js';

describe('Midtrans notification signature verification', () => {
  afterEach(() => {
    delete process.env.MIDTRANS_SERVER_KEY;
    delete process.env.MIDTRANS_ENV;
  });

  it('accepts a valid signature and rejects tampered notification values', () => {
    process.env.MIDTRANS_SERVER_KEY = 'sandbox-test-key';
    process.env.MIDTRANS_ENV = 'sandbox';
    const orderId = 'PP-test-order';
    const statusCode = '200';
    const grossAmount = '15000.00';
    const signature = createHash('sha512')
      .update(`${orderId}${statusCode}${grossAmount}sandbox-test-key`)
      .digest('hex');
    const notification = {
      order_id: orderId,
      status_code: statusCode,
      gross_amount: grossAmount,
      signature_key: signature,
    };

    expect(verifyMidtransSignature(notification)).toBe(true);
    expect(verifyMidtransSignature({ ...notification, gross_amount: '1.00' })).toBe(false);
    expect(verifyMidtransSignature({ ...notification, signature_key: 'bad' })).toBe(false);
  });

  it('refuses to process notifications unless Sandbox is explicitly configured', () => {
    process.env.MIDTRANS_SERVER_KEY = 'sandbox-test-key';
    expect(() => verifyMidtransSignature({
      order_id: 'order',
      status_code: '200',
      gross_amount: '10.00',
      signature_key: 'anything',
    })).toThrow(/Sandbox configuration/);
  });
});
