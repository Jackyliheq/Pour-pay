import type { VercelRequest, VercelResponse } from '@vercel/node';
import type { User } from '@supabase/supabase-js';
import { supabaseAdmin } from './supabase.js';

export type AppRole = 'owner' | 'cashier';

export interface Actor {
  id: string;
  role: AppRole;
  cashier_id: string | null;
}

export interface AuthTokens {
  accessToken: string;
  refreshToken: string;
}

const accessCookie = 'pourpay_access';
const refreshCookie = 'pourpay_refresh';

function cookieValue(request: VercelRequest, name: string): string | null {
  const cookies = request.headers.cookie?.split(';') ?? [];
  const value = cookies.map((cookie) => cookie.trim())
    .find((cookie) => cookie.startsWith(`${name}=`))
    ?.slice(name.length + 1);
  if (!value) return null;
  try {
    return decodeURIComponent(value);
  } catch {
    return null;
  }
}

export function getAuthTokens(request: VercelRequest): AuthTokens | null {
  const accessToken = cookieValue(request, accessCookie);
  const refreshToken = cookieValue(request, refreshCookie);
  return accessToken && refreshToken ? { accessToken, refreshToken } : null;
}

export function setAuthCookies(response: VercelResponse, tokens: AuthTokens, secure: boolean) {
  const secureAttribute = secure ? '; Secure' : '';
  response.setHeader('Set-Cookie', [
    `${accessCookie}=${encodeURIComponent(tokens.accessToken)}; Path=/; HttpOnly; SameSite=Lax${secureAttribute}`,
    `${refreshCookie}=${encodeURIComponent(tokens.refreshToken)}; Path=/; HttpOnly; SameSite=Lax${secureAttribute}`,
  ]);
  response.setHeader('Cache-Control', 'no-store');
}

export function clearAuthCookies(response: VercelResponse, secure: boolean) {
  const secureAttribute = secure ? '; Secure' : '';
  response.setHeader('Set-Cookie', [
    `${accessCookie}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0${secureAttribute}`,
    `${refreshCookie}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0${secureAttribute}`,
  ]);
  response.setHeader('Cache-Control', 'no-store');
}

export function requestIsSecure(request: VercelRequest): boolean {
  return request.headers['x-forwarded-proto'] === 'https';
}

export function sendError(
  response: VercelResponse,
  status: number,
  code: string,
  message: string,
) {
  return response.status(status).json({ error: { code, message } });
}

export async function getUser(
  request: VercelRequest,
  response: VercelResponse,
): Promise<User | null> {
  const authorization = request.headers.authorization;
  const token = authorization?.match(/^Bearer\s+(.+)$/i)?.[1]
    ?? cookieValue(request, accessCookie);
  if (!token) {
    sendError(response, 401, 'unauthorized', 'Sign in to continue.');
    return null;
  }

  const { data: { user }, error } = await supabaseAdmin().auth.getUser(token);
  if (error || !user) {
    sendError(response, 401, 'unauthorized', 'Your session is invalid or expired.');
    return null;
  }
  return user;
}

export async function getActor(
  request: VercelRequest,
  response: VercelResponse,
): Promise<Actor | null> {
  const user = await getUser(request, response);
  if (!user) return null;

  const { data, error } = await supabaseAdmin()
    .from('user_profiles')
    .select('id, role, cashier_id, is_active')
    .eq('id', user.id)
    .maybeSingle();
  if (error) {
    console.error('Failed to load authorization profile:', error.message);
    sendError(response, 500, 'authorization_unavailable', 'Account access could not be checked.');
    return null;
  }
  if (!data || !data.is_active || (data.role !== 'owner' && data.role !== 'cashier')) {
    sendError(response, 403, 'account_inactive', 'This account is not active.');
    return null;
  }
  return { id: data.id, role: data.role, cashier_id: data.cashier_id };
}
