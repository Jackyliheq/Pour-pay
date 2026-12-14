import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { requestIsSecure, sendError, setAuthCookies } from '../../../src/server/http.js';
import { supabaseAdmin, supabaseAuthClient } from '../../../src/server/supabase.js';

const loginInput = z.object({
  email: z.string().trim().email().max(254),
  password: z.string().min(1).max(128),
}).strict();

export default async function login(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const parsed = loginInput.safeParse(request.body);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_credentials', 'Email or password is invalid.');
  }

  const { data: session, error: loginError } = await supabaseAuthClient()
    .auth.signInWithPassword(parsed.data);
  if (loginError || !session.session || !session.user) {
    return sendError(response, 401, 'invalid_credentials', 'Email or password is incorrect.');
  }
  const { data: profile, error: profileError } = await supabaseAdmin()
    .from('user_profiles')
    .select('id, role, cashier_id, is_active')
    .eq('id', session.user.id)
    .maybeSingle();
  if (profileError) {
    console.error('Failed to authorize sign-in:', profileError.message);
    return sendError(response, 500, 'authorization_unavailable', 'Account access could not be checked.');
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

  setAuthCookies(response, {
    accessToken: session.session.access_token,
    refreshToken: session.session.refresh_token,
  }, requestIsSecure(request));
  return response.status(200).json({
    user: {
      id: profile.id,
      email: session.user.email,
      role: profile.role,
      cashier_id: profile.cashier_id,
      cashier_name: cashierName,
    },
  });
}
