import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getActor, sendError } from '../../../src/server/http.js';
import { createMidtransQris } from '../../../src/server/midtrans.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

const qrisInput = z.object({
  operation_id: z.string().uuid(),
  client_uuid: z.string().uuid(),
  invoice_no: z.string().trim().min(1).max(64),
  order_type: z.enum(['TAKEAWAY', 'DINE_IN']),
  customer_name: z.string().trim().max(100).default(''),
  customer_age: z.number().int().min(1).max(120).nullable().default(null),
  table_number: z.string().trim().max(30).default(''),
  total_amount: z.number().int().positive(),
  cashier_id: z.string().uuid().nullable().default(null),
  cashier_name: z.string().trim().max(40).default(''),
  created_at: z.string().datetime({ offset: true }),
  items: z.array(z.object({
    product_id: z.string().uuid().nullable().default(null),
    product_name: z.string().trim().min(1).max(100),
    variant_summary: z.string().max(200).default(''),
    unit_price: z.number().int().nonnegative(),
    quantity: z.number().int().positive().max(999),
  }).strict()).min(1).max(100),
}).strict().refine((value) => value.items.reduce((sum, item) => sum + item.unit_price * item.quantity, 0) === value.total_amount, {
  message: 'Item subtotals do not match the transaction total.',
}).refine((value) => value.customer_age === null || value.customer_name.length > 0, {
  message: 'Customer age requires a customer name.',
});

export default async function qris(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const actor = await getActor(request, response);
  if (!actor) return;
  const parsed = qrisInput.safeParse(request.body);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_payment', 'QRIS payment details are invalid.');
  }
  if (actor.role === 'cashier' && parsed.data.cashier_id !== actor.cashier_id) {
    return sendError(response, 403, 'cashier_mismatch', 'The selected cashier does not match this account.');
  }

  const database = supabaseAdmin();
  const { data: reservation, error: reserveError } = await database.rpc('create_qris_payment', {
    p_operation_id: parsed.data.operation_id,
    p_actor_id: actor.id,
    p_transaction: parsed.data,
  });
  if (reserveError || !reservation) {
    console.error('Failed to reserve QRIS payment:', reserveError?.message);
    return sendError(response, 409, 'payment_rejected', 'QRIS payment could not be started.');
  }

  if (reservation.qr_action_url) {
    return response.status(200).json({ payment: reservation });
  }
  if (reservation.status !== 'pending') {
    return sendError(response, 409, 'payment_not_pending', 'This payment can no longer be started.');
  }

  try {
    const gateway = await createMidtransQris(
      parsed.data.invoice_no,
      parsed.data.total_amount,
    );
    const { data: payment, error } = await database.rpc('complete_qris_creation', {
      p_payment_id: reservation.id,
      p_qr_action_url: gateway.qrActionUrl,
      p_expires_at: gateway.expiresAt,
    });
    if (error || !payment) {
      console.error('Failed to save Midtrans QRIS details:', error?.message);
      await database.rpc('fail_qris_creation', { p_payment_id: reservation.id });
      return sendError(response, 502, 'payment_setup_failed', 'QRIS was created but could not be prepared for checkout.');
    }
    return response.status(201).json({ payment });
  } catch (error) {
    console.error('Midtrans Sandbox QRIS request failed:', error instanceof Error ? error.message : 'unknown error');
    await database.rpc('fail_qris_creation', { p_payment_id: reservation.id });
    return sendError(response, 502, 'gateway_unavailable', 'Midtrans Sandbox could not create the QRIS payment.');
  }
}
