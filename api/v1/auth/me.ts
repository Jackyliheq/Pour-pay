import type { VercelRequest, VercelResponse } from '@vercel/node';
import { getUser, sendError } from '../../../src/server/http.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

export default async function me(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'GET') {
    response.setHeader('Allow', 'GET');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }

  const user = await getUser(request, response);
  if (!user) return;

  const { data: profile, error } = await supabaseAdmin()
    .from('user_profiles')
    .select('id, role, cashier_id, is_active')
    .eq('id', user.id)
    .maybeSingle();

  if (error) {
    console.error('Failed to load user profile:', error.message);
    return sendError(response, 500, 'profile_unavailable', 'Profile could not be loaded.');
  }
  if (!profile || !profile.is_active) {
    return sendError(response, 403, 'account_inactive', 'This account is not active.');
  }
  let cashierName: string | null = null;
  if (profile.role === 'cashier' && profile.cashier_id) {
    const { data: cashier, error: cashierError } = await supabaseAdmin()
      .from('cashiers')
      .select('name, is_active')
      .eq('id', profile.cashier_id)
      .maybeSingle();
    if (cashierError) {
      console.error('Failed to load cashier profile:', cashierError.message);
      return sendError(response, 500, 'profile_unavailable', 'Profile could not be loaded.');
    }
    if (!cashier?.is_active) {
      return sendError(response, 403, 'account_inactive', 'This cashier account is not active.');
    }
    cashierName = cashier.name;
  }

  return response.status(200).json({
    user: {
      ...profile,
      id: user.id,
      email: user.email ?? '',
      cashier_name: cashierName,
    },
  });
}
