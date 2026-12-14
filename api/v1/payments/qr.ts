import type { VercelRequest, VercelResponse } from '@vercel/node';
import { getActor, sendError } from '../../../src/server/http.js';
import { fetchMidtransQr } from '../../../src/server/midtrans.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

export default async function paymentQr(request: VercelRequest, response: VercelResponse) {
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
    .select('qr_action_url, transactions!inner(cashier_id)')
    .eq('id', id)
    .maybeSingle();
  if (error) {
    console.error('Failed to load QRIS image reference:', error.message);
    return sendError(response, 500, 'payment_unavailable', 'QRIS image could not be loaded.');
  }
  if (!data || !data.qr_action_url) {
    return sendError(response, 404, 'qr_not_found', 'QRIS image was not found.');
  }
  const transaction = Array.isArray(data.transactions) ? data.transactions[0] : data.transactions;
  if (actor.role === 'cashier' && transaction?.cashier_id !== actor.cashier_id) {
    return sendError(response, 403, 'payment_forbidden', 'This payment is not available to this account.');
  }

  try {
    const qr = await fetchMidtransQr(data.qr_action_url);
    response.setHeader('Content-Type', qr.contentType);
    response.setHeader('Cache-Control', 'private, no-store');
    return response.status(200).send(qr.image);
  } catch (error) {
    console.error('Failed to fetch Midtrans QRIS image:', error instanceof Error ? error.message : 'unknown error');
    return sendError(response, 502, 'qr_unavailable', 'Midtrans QRIS image is temporarily unavailable.');
  }
}
