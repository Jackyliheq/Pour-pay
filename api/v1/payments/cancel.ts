import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getActor, sendError } from '../../../src/server/http.js';
import { cancelMidtransPayment, getMidtransStatus } from '../../../src/server/midtrans.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

export default async function cancelPayment(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const actor = await getActor(request, response);
  if (!actor) return;
  const parsed = z.object({ id: z.string().uuid() }).safeParse(request.query);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_payment_id', 'Payment ID is invalid.');
  }

  const database = supabaseAdmin();
  const { data: payment, error } = await database
    .from('payments')
    .select('provider_reference, status, amount, transactions!inner(cashier_id)')
    .eq('id', parsed.data.id)
    .maybeSingle();
  if (error) {
    console.error('Failed to load payment for cancellation:', error.message);
    return sendError(response, 500, 'payment_unavailable', 'Payment could not be loaded.');
  }
  if (!payment) return sendError(response, 404, 'payment_not_found', 'Payment was not found.');
  const transaction = Array.isArray(payment.transactions) ? payment.transactions[0] : payment.transactions;
  if (actor.role === 'cashier' && transaction?.cashier_id !== actor.cashier_id) {
    return sendError(response, 403, 'payment_forbidden', 'This payment is not available to this account.');
  }
  if (payment.status !== 'pending') {
    return response.status(200).json({ status: payment.status });
  }

  try {
    await cancelMidtransPayment(payment.provider_reference);
    const current = await getMidtransStatus(payment.provider_reference);
    if (Number(current.gross_amount) !== payment.amount || current.currency !== 'IDR') {
      return sendError(response, 422, 'payment_mismatch', 'Midtrans payment details do not match.');
    }
    const { error: updateError } = await database.rpc('apply_midtrans_status', {
      p_order_id: current.order_id,
      p_amount: payment.amount,
      p_status: current.transaction_status,
      p_fraud_status: current.fraud_status ?? null,
    });
    if (updateError) {
      console.error('Failed to apply Midtrans cancellation:', updateError.message);
      return sendError(response, 502, 'payment_update_failed', 'Payment status could not be updated.');
    }
    return response.status(200).json({ status: current.transaction_status });
  } catch (cancelError) {
    console.error('Midtrans cancellation failed:', cancelError instanceof Error ? cancelError.message : 'unknown error');
    return sendError(response, 502, 'cancel_failed', 'Midtrans could not cancel this payment.');
  }
}
