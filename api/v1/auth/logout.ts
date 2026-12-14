import type { VercelRequest, VercelResponse } from '@vercel/node';
import { clearAuthCookies, getAuthTokens, requestIsSecure, sendError } from '../../../src/server/http.js';
import { supabaseAuthClient } from '../../../src/server/supabase.js';

export default async function logout(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'POST') {
    response.setHeader('Allow', 'POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }
  const tokens = getAuthTokens(request);
  if (!tokens) {
    clearAuthCookies(response, requestIsSecure(request));
    return response.status(204).end();
  }

  const client = supabaseAuthClient();
  const { error: sessionError } = await client.auth.setSession({
    access_token: tokens.accessToken,
    refresh_token: tokens.refreshToken,
  });
  if (sessionError) {
    clearAuthCookies(response, requestIsSecure(request));
    return response.status(204).end();
  }
  const { error } = await client.auth.signOut({ scope: 'global' });
  if (error) {
    console.error('Failed to revoke sign-out session:', error.message);
    return sendError(response, 502, 'logout_failed', 'Session could not be revoked.');
  }
  clearAuthCookies(response, requestIsSecure(request));
  return response.status(204).end();
}
