import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getActor, sendError } from '../../../src/server/http.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

const transactionInput = z.object({
  operation_id: z.string().uuid(),
  client_uuid: z.string().uuid(),
  invoice_no: z.string().trim().min(1).max(64),
  order_type: z.enum(['TAKEAWAY', 'DINE_IN']),
  customer_name: z.string().trim().max(100).default(''),
  customer_age: z.number().int().min(1).max(120).nullable().default(null),
  table_number: z.string().trim().max(30).default(''),
  total_amount: z.number().int().positive(),
  payment_method: z.literal('CASH'),
  cash_received: z.number().int().nonnegative(),
  change_amount: z.number().int().nonnegative(),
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
}).strict().refine((value) => value.cash_received - value.total_amount === value.change_amount, {
  message: 'Cash and change do not match the transaction total.',
}).refine((value) => value.customer_age === null || value.customer_name.length > 0, {
  message: 'Customer age requires a customer name.',
}).refine((value) => value.items.reduce((sum, item) => sum + item.unit_price * item.quantity, 0) === value.total_amount, {
  message: 'Item subtotals do not match the transaction total.',
});

export default async function transactions(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'POST' && request.method !== 'GET') {
    response.setHeader('Allow', 'GET, POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }

  const actor = await getActor(request, response);
  if (!actor) return;
  const database = supabaseAdmin();

  if (request.method === 'GET') {
    const from = typeof request.query.from === 'string' ? request.query.from : undefined;
    const to = typeof request.query.to === 'string' ? request.query.to : undefined;
    const limit = Number(request.query.limit ?? 100);
    if (!Number.isInteger(limit) || limit < 1 || limit > 500) {
      return sendError(response, 400, 'invalid_limit', 'Limit must be between 1 and 500.');
    }

    let query = database.from('transactions')
      .select('*, transaction_items(*), payments(id)')
      .order('created_at', { ascending: false })
      .limit(limit);
    if (from) query = query.gte('created_at', from);
    if (to) query = query.lt('created_at', to);
    if (actor.role === 'cashier' && actor.cashier_id) {
      query = query.eq('cashier_id', actor.cashier_id);
    }
    const { data, error } = await query;
    if (error) {
      console.error('Failed to list transactions:', error.message);
      return sendError(response, 500, 'transactions_unavailable', 'Transactions could not be loaded.');
    }
    return response.status(200).json({ transactions: data });
  }

  const parsed = transactionInput.safeParse(request.body);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_transaction', 'Transaction details are invalid.');
  }
  if (actor.role === 'cashier' && parsed.data.cashier_id !== actor.cashier_id) {
    return sendError(response, 403, 'cashier_mismatch', 'The selected cashier does not match this account.');
  }

  const { data, error } = await database.rpc('create_cash_transaction', {
    p_operation_id: parsed.data.operation_id,
    p_actor_id: actor.id,
    p_transaction: parsed.data,
  });

  if (error) {
    console.error('Failed to create transaction:', error.message);
    return sendError(response, 409, 'transaction_rejected', 'Transaction could not be recorded.');
  }
  return response.status(201).json({ transaction: data });
}
