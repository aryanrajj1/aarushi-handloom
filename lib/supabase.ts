import { createClient } from '@supabase/supabase-js';

// Netlify may define either the modern publishable-key variable or the
// legacy anon-key variable. Both are public client keys; never place a
// service-role/secret key in a NEXT_PUBLIC variable.
const url = process.env.NEXT_PUBLIC_SUPABASE_URL?.trim();
const key = (
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ||
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
)?.trim();

export const supabase = url && key ? createClient(url, key, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true,
    storage: typeof window === 'undefined' ? undefined : window.localStorage,
  },
}) : null;
