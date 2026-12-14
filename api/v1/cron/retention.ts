import type { VercelRequest, VercelResponse } from '@vercel/node';
import { supabaseAdmin } from '../../../src/server/supabase.js';

export default async function retentionJob(
  request: VercelRequest,
  response: VercelResponse,
) {
  if (request.method !== 'GET' && request.method !== 'POST') {
    response.setHeader('Allow', 'GET, POST');
    return response.status(405).json({ error: 'method_not_allowed' });
  }
  const secret = process.env.CRON_SECRET;
  if (!secret || request.headers.authorization !== `Bearer ${secret}`) {
    return response.status(401).json({ error: 'unauthorized' });
  }

  const { data, error } = await supabaseAdmin().rpc('purge_expired_customer_data');
  if (error) {
    console.error('Customer data retention job failed:', error.message);
    return response.status(500).json({ error: 'retention_failed' });
  }
  return response.status(200).json({ purged_transactions: data });
}
