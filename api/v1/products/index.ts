import type { VercelRequest, VercelResponse } from '@vercel/node';
import { z } from 'zod';
import { getActor, sendError } from '../../../src/server/http.js';
import { supabaseAdmin } from '../../../src/server/supabase.js';

const productInput = z.object({
  client_uuid: z.string().uuid(),
  name: z.string().trim().min(1).max(100),
  category: z.string().trim().min(1).max(60),
  price: z.number().int().nonnegative(),
  image_ref: z.string().max(500).default(''),
  is_asset: z.boolean().default(true),
  has_variants: z.boolean().default(true),
  is_available: z.boolean().default(true),
  deleted_at: z.string().datetime({ offset: true }).nullable().default(null),
}).strict();

export default async function products(request: VercelRequest, response: VercelResponse) {
  if (request.method !== 'GET' && request.method !== 'POST') {
    response.setHeader('Allow', 'GET, POST');
    return sendError(response, 405, 'method_not_allowed', 'Method not allowed.');
  }

  const actor = await getActor(request, response);
  if (!actor) return;

  if (request.method === 'GET') {
    const { data, error } = await supabaseAdmin()
      .from('products')
      .select('*')
      .order('category')
      .order('name');

    if (error) {
      console.error('Failed to list products:', error.message);
      return sendError(response, 500, 'products_unavailable', 'Menu could not be loaded.');
    }
    return response.status(200).json({ products: data });
  }

  if (actor.role !== 'owner') {
    return sendError(response, 403, 'owner_required', 'Only the owner can edit the menu.');
  }

  const parsed = productInput.safeParse(request.body);
  if (!parsed.success) {
    return sendError(response, 400, 'invalid_product', 'Product details are invalid.');
  }

  const { data, error } = await supabaseAdmin()
    .from('products')
    .upsert(parsed.data, { onConflict: 'client_uuid' })
    .select()
    .single();

  if (error) {
    console.error('Failed to save product:', error.message);
    return sendError(response, 409, 'product_conflict', 'Menu conflicts with an existing product or could not be saved.');
  }
  return response.status(200).json({ product: data });
}
