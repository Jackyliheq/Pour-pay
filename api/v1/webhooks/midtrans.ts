import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getMidtransStatus, verifyMidtransSignature } from '../../../src/server/midtrans.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

const notificationSchema = z.object({
  order_id: z.string().min(1),
  status_code: z.string().min(1),
  gross_amount: z.string().min(1),
  signature_key: z.string().min(1),
});

export default async function midtransWebhook(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return response.status(405).json({ error: 'method_not_allowed' });
  }
  const parsed = notificationSchema.safeParse(request.body);
  if (!parsed.success) {
    return response.status(400).json({ error: 'invalid_notification' });
  }

  try {
    const body = parsed.data;
    if (!verifyMidtransSignature(body)) {
      return response.status(401).json({ error: 'invalid_signature' });
    }
    const gatewayStatus = await getMidtransStatus(body.order_id);
    if (
      gatewayStatus.order_id !== body.order_id ||
      gatewayStatus.currency !== 'IDR' ||
      Number(gatewayStatus.gross_amount) !== Number(body.gross_amount)
    ) {
      return response.status(422).json({ error: 'notification_mismatch' });
    }
    const { error } = await supabaseAdmin().rpc('apply_midtrans_status', {
      p_order_id: gatewayStatus.order_id,
      p_amount: Number(gatewayStatus.gross_amount),
      p_status: gatewayStatus.transaction_status,
      p_fraud_status: gatewayStatus.fraud_status ?? null,
    });
    if (error) {
      console.error('Failed to apply Midtrans notification:', error.message);
      return response.status(500).json({ error: 'status_update_failed' });
    }
    return response.status(200).json({ status: 'ok' });
  } catch (error) {
    console.error('Failed to verify Midtrans status:', error instanceof Error ? error.message : 'unknown error');
    return response.status(502).json({ error: 'gateway_status_unavailable' });
  }
}
