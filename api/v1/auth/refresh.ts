import type { VercelRequest, VercelResponse } from '@vercel/node';
import { clearAuthCookies, getAuthTokens, requestIsSecure, sendError, setAuthCookies } from '../../../src/server/http.js';
import { supabaseAdmin, supabaseAuthClient } from '../../../src/server/supabase.js';

export default async function refresh(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const tokens = getAuthTokens(request);
  if (!tokens) {
    clearAuthCookies(response, requestIsSecure(request));
    return sendError(response, 401, 'session_missing', 'Sign in again to continue.');
  }

  const { data, error } = await supabaseAuthClient().auth.refreshSession({
    refresh_token: tokens.refreshToken,
  });
  if (error || !data.session || !data.user) {
    clearAuthCookies(response, requestIsSecure(request));
    return sendError(response, 401, 'session_expired', 'Your session expired. Sign in again.');
  }
  const { data: profile, error: profileError } = await supabaseAdmin()
    .from('user_profiles')
    .select('id, role, cashier_id, is_active')
    .eq('id', data.user.id)
    .maybeSingle();
  if (profileError) {
    console.error('Failed to authorize refreshed session:', profileError.message);
    return sendError(response, 500, 'authorization_unavailable', 'Account access could not be checked.');
  }
  if (!profile || !profile.is_active) {
    clearAuthCookies(response, requestIsSecure(request));
    return sendError(response, 403, 'account_inactive', 'This account is not active.');
  }

  setAuthCookies(response, {
    accessToken: data.session.access_token,
    refreshToken: data.session.refresh_token,
  }, requestIsSecure(request));
  return response.status(200).json({ status: 'refreshed' });
}
