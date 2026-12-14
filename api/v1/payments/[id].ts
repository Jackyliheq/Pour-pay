import type { VercelRequest, VercelResponse } from '@vercel/node';
import { getActor, sendError } from '../../../src/server/http.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

export default async function paymentStatus(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'GET') {
    response.setHeader('Allow', 'GET');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const actor = await getActor(request, response);
  if (!actor) return;
  const id = request.query.id;
  if (typeof id !== 'string') {
    return sendError(response, 400, 'invalid_payment_id', 'Payment ID is invalid.');
  }

  const { data, error } = await supabaseAdmin()
    .from('payments')
    .select('id, transaction_id, provider_reference, method, amount, status, qr_action_url, expires_at, paid_at, transactions!inner(created_by, cashier_id)')
    .eq('id', id)
    .maybeSingle();
  if (error) {
    console.error('Failed to load payment status:', error.message);
    return sendError(response, 500, 'payment_unavailable', 'Payment status could not be loaded.');
  }
  if (!data) return sendError(response, 404, 'payment_not_found', 'Payment was not found.');
  const transaction = Array.isArray(data.transactions) ? data.transactions[0] : data.transactions;
  if (actor.role === 'cashier' && transaction?.cashier_id !== actor.cashier_id) {
    return sendError(response, 403, 'payment_forbidden', 'This payment is not available to this account.');
  }
  return response.status(200).json({
    payment: {
      id: data.id,
      transaction_id: data.transaction_id,
      provider_reference: data.provider_reference,
      method: data.method,
      amount: data.amount,
      status: data.status,
      qr_action_url: data.qr_action_url,
      expires_at: data.expires_at,
      paid_at: data.paid_at,
    },
  });
}
