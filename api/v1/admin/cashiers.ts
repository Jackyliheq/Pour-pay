import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getActor, sendError } from '../../../src/server/http.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

const cashierInput = z.object({
  name: z.string().trim().min(1).max(40),
  email: z.string().trim().email().max(254),
  temporary_password: z.string().min(12).max(128),
}).strict();

export default async function createCashier(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const actor = await getActor(request, response);
  if (!actor) return;
  if (actor.role !== 'owner') {
    return sendError(response, 403, 'owner_required', 'Only the owner can create cashier accounts.');
  }
  const parsed = cashierInput.safeParse(request.body);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_cashier', 'Cashier details are invalid.');
  }

  const database = supabaseAdmin();
  const { data: cashier, error: cashierError } = await database
    .from('cashiers')
    .insert({ name: parsed.data.name })
    .select('id, name')
    .single();
  if (cashierError) {
    console.error('Failed to create cashier profile:', cashierError.message);
    return sendError(response, 409, 'cashier_create_failed', 'Cashier profile could not be created.');
  }

  const { data: created, error: authError } = await database.auth.admin.createUser({
    email: parsed.data.email,
    password: parsed.data.temporary_password,
    email_confirm: true,
  });
  if (authError || !created.user) {
    await database.from('cashiers').delete().eq('id', cashier.id);
    console.error('Failed to provision cashier account:', authError?.message);
    return sendError(response, 409, 'account_create_failed', 'Cashier account could not be created.');
  }

  const { error: profileError } = await database.from('user_profiles').insert({
    id: created.user.id,
    role: 'cashier',
    cashier_id: cashier.id,
  });
  if (profileError) {
    await database.auth.admin.deleteUser(created.user.id);
    await database.from('cashiers').delete().eq('id', cashier.id);
    console.error('Failed to save cashier access profile:', profileError.message);
    return sendError(response, 500, 'profile_create_failed', 'Cashier access could not be configured.');
  }
  const { error: linkError } = await database
    .from('cashiers')
    .update({ auth_user_id: created.user.id })
    .eq('id', cashier.id);
  if (linkError) {
    await database.from('user_profiles').delete().eq('id', created.user.id);
    await database.auth.admin.deleteUser(created.user.id);
    await database.from('cashiers').delete().eq('id', cashier.id);
    console.error('Failed to link cashier profile and account:', linkError.message);
    return sendError(response, 500, 'cashier_link_failed', 'Cashier account could not be linked.');
  }
  return response.status(201).json({ cashier: { id: cashier.id, name: cashier.name } });
}
